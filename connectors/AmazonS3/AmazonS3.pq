[
    Version = "2.1.55",
    Requires = [
        Legacy = "[0.0,)",
        DataSource = "[0.0,)",
        Extensibility = "[0.0,)",
        Crypto = "[0.0,)",
        Action = "[0.0,)",
        AmazonS3Storage = "[0.0,)"
    ]
]
section AmazonS3;
ResourcePathSeparator = ";";
DefaultRegion = "us-east-1";
S3Service = "s3";
AccountEndpoint = "https://s3.amazonaws.com";
// GetFormula emits a fixed-depth lookup chain for static data-source discovery.
FormulaPathDepth = 8;

// ========== SigV4 Signing ==========
GetSignatureKey = (secret as text, date as text, region as text, service as text, request as text) as binary =>
    let
        dateKey = Crypto.CreateHmac(CryptoAlgorithm.SHA256, Text.ToBinary("AWS4" & secret, TextEncoding.Utf8), Text.ToBinary(date, TextEncoding.Utf8)),
        regionKey = Crypto.CreateHmac(CryptoAlgorithm.SHA256, dateKey, Text.ToBinary(region, TextEncoding.Utf8)),
        serviceKey = Crypto.CreateHmac(CryptoAlgorithm.SHA256, regionKey, Text.ToBinary(service, TextEncoding.Utf8)),
        signingKey = Crypto.CreateHmac(CryptoAlgorithm.SHA256, serviceKey, Text.ToBinary(request, TextEncoding.Utf8))
    in
        signingKey;

GetRegionFromHost = (host as text) as text =>
    let
        hostParts = Text.Split(host, "."),
        region =
            // Virtual-hosted bucket URL: mybucket.s3.us-west-2.amazonaws.com
            if List.Count(hostParts) = 5 and hostParts{1} = "s3" and hostParts{3} = "amazonaws" then
                hostParts{2}
            // Regional endpoint without bucket: s3.us-west-2.amazonaws.com
            else if List.Count(hostParts) >= 3 and hostParts{0} = "s3" and hostParts{1} <> "amazonaws" then
                hostParts{1}
            else
                DefaultRegion
    in
        region;

BuildCanonicalQueryString = (queryParams as nullable record) as text =>
    let
        result = if queryParams = null or Record.FieldCount(queryParams) = 0 then
            ""
        else
            let
                fieldNames = List.Sort(Record.FieldNames(queryParams)),
                encoded = List.Transform(fieldNames, (name) =>
                    Uri.EscapeDataString(name) & "=" & Uri.EscapeDataString(Record.Field(queryParams, name))
                )
            in
                Text.Combine(encoded, "&")
    in
        result;


GetAuthHeaders = (url as text, httpVerb as text, optional queryParams as record, optional contentBinary as nullable binary) as record =>
    let
        time = DateTimeZone.UtcNow(),
        datetime = DateTimeZone.ToText(time, [Format = "yyyyMMdd'T'HHmmss'Z'", Culture = ""]),
        date = DateTimeZone.ToText(time, [Format = "yyyyMMdd", Culture = ""]),

        contentHash = Binary.ToText(Crypto.CreateHash(CryptoAlgorithm.SHA256, contentBinary ?? #binary({})), BinaryEncoding.Hex),

        parts = Uri.Parts(url),
        host = parts[Host],
        path = parts[Path],
        port = parts[Port],
        scheme = parts[Scheme],
        // Legacy TestConnection retains HTTP handling; browsing validates HTTPS separately.
        isDefaultPort = port = null or (scheme = "http" and port = 80) or (scheme = "https" and port = 443),
        fullHost = if isDefaultPort then host else host & ":" & Number.ToText(port),

        canonicalQueryString = BuildCanonicalQueryString(queryParams),
        canonicalHeaders = "host:" & fullHost & "#(lf)x-amz-content-sha256:" & contentHash & "#(lf)x-amz-date:" & datetime & "#(lf)",
        signedHeaders = "host;x-amz-content-sha256;x-amz-date",
        canonicalRequest = httpVerb & "#(lf)" & path & "#(lf)" & canonicalQueryString & "#(lf)" & canonicalHeaders & "#(lf)" & signedHeaders & "#(lf)" & contentHash,

        algorithm = "AWS4-HMAC-SHA256",
        region = GetRegionFromHost(host),
        request = "aws4_request",
        credentialScope = date & "/" & region & "/" & S3Service & "/" & request,
        stringToSign = algorithm & "#(lf)" & datetime & "#(lf)" & credentialScope & "#(lf)" & Binary.ToText(Crypto.CreateHash(CryptoAlgorithm.SHA256, Text.ToBinary(canonicalRequest, TextEncoding.Utf8)), BinaryEncoding.Hex),

        Credential = Extension.CurrentCredential(),
        signingKey = GetSignatureKey(Credential[Password], date, region, S3Service, request),
        signature = Binary.ToText(Crypto.CreateHmac(CryptoAlgorithm.SHA256, signingKey, Text.ToBinary(stringToSign, TextEncoding.Utf8)), BinaryEncoding.Hex),

        authorization = algorithm & " Credential=" & Credential[Username] & "/" & credentialScope & ", SignedHeaders=" & signedHeaders & ", Signature=" & signature,
        headers = [
            #"x-amz-date" = datetime,
            #"x-amz-content-sha256" = contentHash,
            Authorization = authorization
        ]
    in
        headers;

// ========== S3 API Functions ==========

S3.MakeBucketUrl = (bucket as text, region as text) as text =>
    "https://" & bucket & ".s3." & region & ".amazonaws.com";

// Browse validation must not normalize the persisted credential identity.
S3.ValidateUrl = (url as text) as text =>
    let
        parts = Uri.Parts(url),
        checkedScheme =
            if Text.Lower(parts[Scheme]) = "https" then
                url
            else
                error Error.Record("DataSource.Error", Extension.LoadString("UrlMustUseHttps")),
        // Only account or virtual-hosted bucket endpoints are supported, not paths.
        checkedPath =
            if parts[Path] = "/" then
                checkedScheme
            else
                error Error.Record("DataSource.Error", Extension.LoadString("UnsupportedUrl"))
    in
        checkedPath;

// Parse without validation so metadata discovery can retain legacy endpoint identities.
S3.ParseHost = (url as text) as record =>
    let
        parts = Uri.Parts(url),
        host = Text.Lower(parts[Host]),
        suffix = ".amazonaws.com",
        labels =
            if Text.EndsWith(host, suffix) then
                Text.Split(Text.Start(host, Text.Length(host) - Text.Length(suffix)), ".")
            else
                {},
        // Match from the right: bucket names may contain dots or start with "s3-".
        markerPositions = List.Select(
            List.Positions(labels),
            each labels{_} = "s3" or Text.StartsWith(labels{_}, "s3-")
        ),
        markerIndex = if List.IsEmpty(markerPositions) then -1 else List.Last(markerPositions),
        marker = if markerIndex >= 0 then labels{markerIndex} else null,
        bucketLabels = if marker <> null then List.FirstN(labels, markerIndex) else {},
        tailLabels = if marker <> null then List.Skip(labels, markerIndex + 1) else {},
        region =
            if marker = null then
                null
            else if Text.StartsWith(marker, "s3-") then
                Text.AfterDelimiter(marker, "-")
            else if List.IsEmpty(tailLabels) then
                null
            else
                // Last label, so an intermediate one (the "dualstack" in s3.dualstack.<region>) is skipped.
                List.Last(tailLabels)
    in
        [
            Bucket = if List.IsEmpty(bucketLabels) then null else Text.Combine(bucketLabels, "."),
            Region = region
        ];

S3.ParseEndpoint = (url as text) as record =>
    let
        validatedUrl = S3.ValidateUrl(url),
        endpoint = S3.ParseHost(validatedUrl),
        host = Text.Lower(Uri.Parts(validatedUrl)[Host]),
        isAwsHost = host = "amazonaws.com" or Text.EndsWith(host, ".amazonaws.com"),
        bucket = endpoint[Bucket],
        region = endpoint[Region],
        bucketPrefix = if bucket = null then "" else bucket & ".",
        regionParts = Text.Split(region ?? "", "-"),
        // Validate region syntax, not a fixed list that would reject newly launched regions.
        validRegion = region = null or (
            List.Count(regionParts) >= 3
                and List.AllTrue(List.Transform(List.RemoveLastN(regionParts, 1),
                    each _ <> "" and Text.Select(_, {"a".."z"}) = _))
                and List.Last(regionParts) <> ""
                and Text.Select(List.Last(regionParts), {"0".."9"}) = List.Last(regionParts)
        ),
        expectedHosts =
            if region = null then
                {bucketPrefix & "s3.amazonaws.com"}
            else
                {
                    bucketPrefix & "s3." & region & ".amazonaws.com",
                    bucketPrefix & "s3-" & region & ".amazonaws.com",
                    bucketPrefix & "s3.dualstack." & region & ".amazonaws.com"
                },
        validEndpoint = not isAwsHost or (
            (bucket = null or S3.IsValidBucketName(bucket))
                and validRegion
                and List.Contains(expectedHosts, host)
        )
    in
        if validEndpoint then endpoint
        else error Error.Record("DataSource.Error", Extension.LoadString("InvalidEndpointUrl"));

// A plain bucket GET supplies x-amz-bucket-region without GetBucketLocation permission.
// Omit ?location=, which suppresses that header; path-style avoids TLS issues for dotted bucket names.
S3.GetBucketRegionAnonymous = (bucket as text) as nullable text =>
    let
        probeUrl = AccountEndpoint & "/" & bucket,
        attempt = try Web.Contents(probeUrl, [
            ManualStatusHandling = {200, 301, 307, 400, 403, 404}
        ])
    in
        if attempt[HasError] then
            null
        else
            let
                buffered = Binary.Buffer(attempt[Value]) meta Value.Metadata(attempt[Value]),
                responseHeaders = Value.Metadata(buffered)[Headers]?,
                headerRegion = if responseHeaders <> null then responseHeaders[#"x-amz-bucket-region"]? else null
            in
                if headerRegion <> null and headerRegion <> "" then headerRegion else null;

S3.GetBucketRegion = (bucket as text) as text =>
    let
        locationUrl = AccountEndpoint & "/" & bucket,
        queryParams = [location = ""],
        headers = GetAuthHeaders(locationUrl, "GET", queryParams),
        attempt = try Web.Contents(locationUrl, [
            Headers = headers,
            Query = queryParams,
            ManualStatusHandling = {200, 301, 307, 400, 403, 404}
        ]),

        // Null allows the anonymous region probe when the signed request cannot answer.
        signedRegion = if attempt[HasError] then
            null
        else
            let
                buffered = Binary.Buffer(attempt[Value]) meta Value.Metadata(attempt[Value]),
                status = Value.Metadata(buffered)[Response.Status],
                rawText = try Text.FromBinary(buffered) otherwise "",
                // Redirects may carry this header; normal GetBucketLocation responses do not.
                responseHeaders = Value.Metadata(buffered)[Headers]?,
                headerRegion = if responseHeaders <> null then responseHeaders[#"x-amz-bucket-region"]? else null
            in
                if headerRegion <> null and headerRegion <> "" then
                    headerRegion
                else if status >= 400 then
                    null
                else if Text.Contains(rawText, "LocationConstraint") then
                    let
                        afterTag = Text.AfterDelimiter(rawText, "LocationConstraint"),
                        region = Text.BetweenDelimiters(afterTag, ">", "<")
                    in
                        if region <> null and region <> "" then region else DefaultRegion
                else
                    // An empty LocationConstraint denotes us-east-1.
                    DefaultRegion,

        result = if signedRegion <> null then
            signedRegion
        else
            let
                fallbackRegion = S3.GetBucketRegionAnonymous(bucket)
            in
                if fallbackRegion <> null then
                    fallbackRegion
                else
                    error Error.Record("DataSource.Error", Extension.LoadString("BucketRegionUnavailable"))
    in
        result;

// ListBuckets returns owned buckets only; shared buckets must be addressed explicitly.
S3.ListBuckets = () as list =>
    let
        headers = GetAuthHeaders(AccountEndpoint, "GET"),
        response = Web.Contents(AccountEndpoint, [Headers = headers]),
        rawText = Text.FromBinary(Binary.Buffer(response)),
        // Restrict parsing to Buckets so owner metadata cannot be mistaken for a bucket.
        bucketsXml = Text.BetweenDelimiters(rawText, "<Buckets>", "</Buckets>") ?? "",
        names = List.Transform(
            List.Skip(Text.Split(bucketsXml, "<Name>")),
            each Text.BeforeDelimiter(_, "</Name>")
        )
    in
        names;

// Keep InvokeWithCredentials as the outer invocation so the engine can rewrite it.
// Probe the export inside its callback: version numbers do not identify module availability.
S3.GetFolderNative = (folderUrl as text, hierarchical as logical) =>
    Extension.InvokeWithCredentials(
        (datasource) =>
            let
                cred = Extension.CurrentCredential(),
                token = cred[Properties]?[SessionToken]?,
                awsCredential = [
                    AuthenticationKind = "AmazonS3Signature",
                    AccessKeyId = cred[Username],
                    SecretAccessKey = cred[Password]
                ]
            in
                if token <> null then awsCredential & [SessionToken = token] else awsCredential,
        () =>
            if not Record.HasFields(#shared, "AmazonS3.Objects") then
                error Error.Record("DataSource.Error", Extension.LoadString("SeekableEngineRequired"))
            else
                #shared[#"AmazonS3.Objects"](folderUrl, [HierarchicalNavigation = hierarchical]));


// ========== Navigation: engine folder value as an expandable tree ==========
// Remove Table.Folder's leaf-grid marker while retaining filesystem and navigation metadata.
// Without per-row helper columns, nested folders use the host's standard table icon.
S3.NavigableFolderView = (folder as table) as table =>
    let
        view = (t as table) as table =>
            let
                expandable = Table.TransformColumns(
                    t,
                    {{"Content", each if _ is binary then _ else @view(_), type any}}
                ),
                navWithMeta = Value.ReplaceType(
                    expandable,
                    Value.ReplaceMetadata(
                        S3.HierarchicalFileType,
                        Record.RemoveFields(Value.Metadata(Value.Type(t)), {"Table.Folder"}, MissingField.Ignore)
                            & Value.Metadata(S3.HierarchicalFileType)
                    )
                )
            in
                // TransformColumns does not retain the native action handlers.
                Table.View(navWithMeta, [
                    OnSelectRows = (condition) => @view(Table.SelectRows(t, condition)),
                    // Forward native versions unchanged; wrapping their Data values breaks staged writes.
                    OnInvoke = (f, a, i) =>
                        if Value.Metadata(Value.Type(f))[Documentation.Name]? = "Value.Versions" then
                            Value.Versions(t)
                        else
                            Function.Invoke(f, List.ReplaceRange(a, i, 1, {navWithMeta})),
                    OnInsertRows = (rowsToInsert) => TableAction.InsertRows(t, rowsToInsert),
                    OnDeleteRows = (selector) => TableAction.DeleteRows(Table.SelectRows(t, selector))
                ])
    in
        view(folder);


// Split a flat key into leaf Name and raw Folder Path; the latter is a label, not an encoded URI.
// This derived view is read-only. Native writes are exposed through hierarchical folders.
S3.FlatLeafNameView = (folder as table) as table =>
    let
        directoryOf = (key as text) as text =>
            let
                lastSeparator = Text.PositionOf(key, "/", Occurrence.Last)
            in
                if lastSeparator < 0 then "" else Text.Start(key, lastSeparator + 1),
        leafOf = (key as text) as text =>
            let
                lastSeparator = Text.PositionOf(key, "/", Occurrence.Last)
            in
                if lastSeparator < 0 then key else Text.Range(key, lastSeparator + 1),
        originalColumns = Table.ColumnNames(folder),
        withLeaf = Table.AddColumn(folder, "_leaf", each leafOf([Name]), type text),
        withFolderPath = Table.AddColumn(withLeaf, "_folderPath", each [Folder Path] & directoryOf([Name]), type text),
        dropped = Table.RemoveColumns(withFolderPath, {"Name", "Folder Path"}),
        renamed = Table.RenameColumns(dropped, {{"_leaf", "Name"}, {"_folderPath", "Folder Path"}}),
        reordered = Table.ReorderColumns(renamed, originalColumns)
    in
        // Column transformations must retain the native filesystem/preview metadata.
        Value.ReplaceType(
            reordered,
            Value.ReplaceMetadata(Value.Type(reordered), Value.Metadata(Value.Type(folder)))
        );

S3.FileSystemType = (hierarchical as logical, optional foldersOnly as logical) as type =>
    let
        contentType =
            if not hierarchical then type binary
            else if foldersOnly = true then
                type any meta [
                    Preview.Delay = "Folder",
                    NavigationTable.ItemKind = "Folder",
                    NavigationTable.IsLeaf = false
                ]
            else type any,
        fileType = type table [
            Content = contentType,
            Name = text,
            Extension = text,
            #"Date accessed" = nullable datetime,
            #"Date modified" = nullable datetime,
            #"Date created" = nullable datetime,
            Attributes = nullable record,
            #"Folder Path" = text
        ] meta [
            Table.NavigationColumn = "Content",
            NavigationTable.NameColumn = "Name",
            NavigationTable.DataColumn = "Content",
            FileSystemTable.ContentColumn = "Content",
            FileSystemTable.FolderPathColumn = "Folder Path",
            FileSystemTable.NameColumn = "Name",
            FileSystemTable.HierarchicalNavigation = hierarchical,
            FileSystemTable.PathSeparator = "/"
        ]
    in
        if hierarchical then
            Value.ReplaceMetadata(
                Type.ReplaceTableKeys(fileType, {[Columns = {"Name"}, Primary = true]}),
                Value.Metadata(fileType)
            )
        else
            fileType meta [Table.Folder = true, NavigationTable.IsLeaf = true];

S3.FlatFileType = S3.FileSystemType(false);
S3.HierarchicalFileType = S3.FileSystemType(true);
S3.BucketFileType = S3.FileSystemType(true, true);

S3.RootPath = (url as nullable text) as text =>
    Text.TrimEnd(url ?? AccountEndpoint, "/") & "/";


// ========== Navigation Helpers ==========
IsHierarchicalNavigationEnabled = (options as nullable record) as logical =>
    let
        enabled = options[HierarchicalNavigation]?
    in
        if enabled = null then false
        else if enabled is logical then enabled
        else error Error.Record("DataSource.Error", Extension.LoadString("HierarchicalNavigationMustBeLogical"));

S3.IsValidBucketName = (name as nullable text) as logical =>
    let
        alphaNumeric = {"a".."z"} & {"0".."9"},
        parts = if name = null then {} else Text.Split(name, "."),
        ipLike = List.Count(parts) = 4
            and List.AllTrue(List.Transform(parts, each _ <> "" and Text.Select(_, {"0".."9"}) = _))
    in
        name <> null
            and Text.Length(name) >= 3 and Text.Length(name) <= 63
            and Text.Select(name, alphaNumeric & {"-", "."}) = name
            and List.Contains(alphaNumeric, Text.Start(name, 1))
            and List.Contains(alphaNumeric, Text.End(name, 1))
            and not Text.Contains(name, "..")
            and not ipLike;

// Recognize only an exact bucket-name equality. Other predicates retain normal enumeration semantics.
S3.TryGetBucketName = (selector as function) as nullable text =>
    let
        expression = try RowExpression.From(selector) otherwise null,
        literal =
            if expression <> null and expression[Kind]? = "Binary" and expression[Operator]? = "Equals" then
                if Value.Equals(expression[Left]?, RowExpression.Column("Name")) then expression[Right]?
                else if Value.Equals(expression[Right]?, RowExpression.Column("Name")) then expression[Left]?
                else null
            else
                null,
        candidate = if literal <> null and literal[Kind]? = "Constant" and literal[Value]? is text
            then literal[Value] else null
    in
        if S3.IsValidBucketName(candidate) then candidate else null;


// ========== Navigation: Bucket-level ==========
S3.NavigateBuckets = (url as nullable text, options as record) as table =>
    let
        endpoint = if url = null then [Bucket = null, Region = null] else S3.ParseEndpoint(url),
        // Keep account discovery lazy so a named lookup need not list owned buckets.
        bucketNames =
            if endpoint[Bucket] <> null then
                {endpoint[Bucket]}
            else
                S3.ListBuckets(),
        // A regional URL avoids region discovery that a non-owner might not be permitted to perform.
        urlRegion = endpoint[Region],
        hierarchical = IsHierarchicalNavigationEnabled(options),
        bucketFolder = (name as text) as table =>
            let
                region = urlRegion ?? S3.GetBucketRegion(name),
                bucketUrl = S3.MakeBucketUrl(name, region)
            in
                S3.GetFolderNative(bucketUrl & "/", hierarchical),

        // Flat account browsing merges files; Folder Path retains each bucket's identity.
        flat =
            if List.Count(bucketNames) = 1 then
                S3.FlatLeafNameView(bucketFolder(bucketNames{0}))
            else
                let
                    combined = Table.Combine(
                        List.Transform(bucketNames, each S3.FlatLeafNameView(bucketFolder(_))),
                        S3.FlatFileType
                    ),
                    // Table.Combine drops the folder-preview metadata. The merged root is the account, not any one bucket.
                    folderType = Value.ReplaceMetadata(
                        S3.FlatFileType,
                        Value.Metadata(S3.FlatFileType) & [FileSystemTable.RootPath = S3.RootPath(url)]
                    )
                in
                    Value.ReplaceType(combined, folderType),

        buildNavigation = (names as list) as table =>
            let
                rootPath = S3.RootPath(url),
                bucketType = Value.ReplaceMetadata(
                    S3.BucketFileType,
                    Value.Metadata(S3.BucketFileType) & [FileSystemTable.RootPath = rootPath]
                ),
                rows = List.Transform(names, (name) => {
                    S3.NavigableFolderView(bucketFolder(name)),
                    name, "", null, null, null, null, rootPath
                })
            in
                #table(bucketType, rows),
        accountHost = Text.Lower(Uri.Parts(url ?? AccountEndpoint)[Host]),
        canFoldBucket = endpoint[Bucket] = null
            and Text.EndsWith(accountHost, ".amazonaws.com")
            and (Text.StartsWith(accountHost, "s3.") or Text.StartsWith(accountHost, "s3-")),
        nav =
            if endpoint[Bucket] <> null then
                S3.NavigableFolderView(bucketFolder(endpoint[Bucket]))
            else if canFoldBucket then
                Table.View(null, [
                    // The schema must not force account discovery before the selector can be folded.
                    GetType = () => Value.Type(buildNavigation({})),
                    GetRows = () => buildNavigation(bucketNames),
                    OnSelectRows = (selector) =>
                        let bucket = S3.TryGetBucketName(selector)
                        in
                            if bucket <> null then buildNavigation({bucket})
                            else Table.SelectRows(buildNavigation(bucketNames), selector)
                ])
            else
                buildNavigation(bucketNames)
    in
        if hierarchical then nav else flat;


// ========== Published Functions ==========

[DataSource.Kind = "AmazonS3", Publish = "AmazonS3.Publish"]
shared AmazonS3.Storage = Value.ReplaceType(AmazonS3.Function, AmazonS3.Type);

// Preserve the stub's endpoint-only check; browsing can require additional permissions.
S3.CheckConnection = (optional url as text, optional roleArn as text) as table =>
    let
        currentCredential = Extension.CurrentCredential(),
        isTestableCredential = currentCredential[AuthenticationKind] = "UsernamePassword",
        result =
            if isTestableCredential then
                let
                    endpoint = url ?? AccountEndpoint,
                    headers = GetAuthHeaders(endpoint, "GET"),
                    webOptions = [
                        Headers = headers,
                        ManualStatusHandling = {404, 403, 400}
                    ],
                    validUrl = if Uri.Parts(endpoint)[Path] = "/" then endpoint
                        else error Error.Record("DataSource.Error", Extension.LoadString("UnsupportedUrl")),
                    response = Web.Contents(validUrl, webOptions),
                    buffered = Binary.Buffer(response) meta Value.Metadata(response),
                    status = Value.Metadata(buffered)[Response.Status],
                    innerResult = if status = 404 then error Error.Record("DataSource.Error", Extension.LoadString("InvalidUrl"))
                        else if status = 400 or status = 403 then
                            let
                                xmlErrorTable = Xml.Tables(buffered),
                                message = xmlErrorTable{0}[Message]?
                            in
                                if message = null then
                                    error Error.Record("DataSource.Error", Extension.LoadString("InvalidUrl"))
                                else
                                    error Error.Record(
                                        "DataSource.Error",
                                        Extension.LoadString("InvalidUrlWithServiceMessage"),
                                        null,
                                        {message}
                                    )
                        else
                            buffered
                in
                    Xml.Tables(innerResult)
            else
                // Preserve the stub's delegation of Aad validation to DMTS/non-M hosts.
                #table({"Success"}, {{"Success"}})
    in
        result;

AmazonS3.Type =
    let
        UrlType = type text meta [
            Documentation.FieldCaption = Extension.LoadString("UrlParameterCaption"),
            Documentation.FieldDescription = Extension.LoadString("UrlParameterDescription"),
            Documentation.SampleValues = { "https://mybucket.s3.us-east-2.amazonaws.com" }
        ],
        RoleArnType = type text meta [
            Documentation.FieldCaption = Extension.LoadString("RoleArnParameterCaption"),
            Documentation.FieldDescription = "The role ARN to be used for access control in Amazon S3.",
            Documentation.SampleValues = { "arn:aws:iam::account-id:role/role-name" }
        ],
        // Keep options generic so navigation controls remain programmatic, not Advanced options UI.
        functionType = type function (
            optional url as UrlType,
            optional roleArn as RoleArnType,
            optional options as record
        ) as table meta [
            Documentation.Name = "Amazon S3",
            Documentation.Caption = Extension.LoadString("FormulaTitle"),
            Documentation.LongDescription = Extension.LoadString("FormulaHelp"),
            Documentation.Examples = {[
                Description = Extension.LoadString("AmazonS3ExampleDescription"),
                Code = "AmazonS3.Storage(""https://mybucket.s3.us-east-2.amazonaws.com"")"
            ]}
        ]
    in
        functionType;

AmazonS3.Function = (optional url as text, optional roleArn as text, optional options as record) as table =>
    let
        credentialKind = Extension.CurrentCredential()[AuthenticationKind]?,
        // An empty url means the same as an omitted one, matching the shipped connector.
        effectiveUrl = if url = "" then null else url,
        effectiveOptions = options ?? [],
        supportedOptionNames = {"HierarchicalNavigation"},
        unsupportedOptionNames = List.Difference(Record.FieldNames(effectiveOptions), supportedOptionNames),
        result =
            if credentialKind = "OAuth" then
                // The engine exposes Aad credentials as OAuth. S3 data access cannot use that token;
                // the private connection check still preserves the stub's delegated Aad validation.
                error Error.Record("DataSource.Error", Extension.LoadString("AadNotSupportedForDataAccess"))
            else
                S3.NavigateBuckets(effectiveUrl, effectiveOptions),
        hierarchical = IsHierarchicalNavigationEnabled(effectiveOptions),
        rootBucket = if effectiveUrl = null then null else S3.ParseHost(effectiveUrl)[Bucket],
        // A hierarchical account root lists buckets; S3 cannot store files at that level.
        isAccountRoot = hierarchical and rootBucket = null,
        accountRootWriteError = () =>
            let
                // A credential or URL error from the root is more specific, so it takes precedence.
                root = try result
            in
                // Handler errors fall back to the engine's generic error unless raised through Table.ViewError.
                error Table.ViewError(
                    if root[HasError] then
                        root[Error]
                    else
                        Error.Record("DataSource.Error", Extension.LoadString("AccountRootNotWritable"))
                ),
        // The engine requests the type before OnTestConnection. Keep its shape independent of browsing;
        // RootPath stays a lazy metadata value so reading it can still resolve a single owned bucket.
        rootShape =
            if hierarchical then
                if rootBucket = null then
                    S3.BucketFileType
                else
                    S3.HierarchicalFileType
            else
                S3.FlatFileType,
        rootType = Value.ReplaceMetadata(
            rootShape,
            Value.Metadata(rootShape) & [
                FileSystemTable.RootPath = Value.Metadata(Value.Type(result))[FileSystemTable.RootPath]
            ]
        )
    in
        if Record.HasFields(effectiveOptions, "SessionToken") then
            error Error.Record("DataSource.Error", Extension.LoadString("SessionTokenOptionNotSupported"))
        else if not List.IsEmpty(unsupportedOptionNames) then
            error Error.Record(
                "DataSource.Error",
                Extension.LoadString("UnsupportedOptions"),
                unsupportedOptionNames,
                {Text.Combine(unsupportedOptionNames, ", "), Text.Combine(supportedOptionNames, ", ")}
            )
        else
            Table.View(null, [
                GetType = () => rootType,
                GetRows = () => result,
                GetRowCount = () => Table.RowCount(result),
                OnSelectRows = (selector) => Table.SelectRows(result, selector),
                OnInvoke = (function, arguments, index) =>
                    if Value.Metadata(Value.Type(function))[Documentation.Name]? = "Value.Versions" and isAccountRoot then
                        accountRootWriteError()
                    else
                        Function.Invoke(function, List.ReplaceRange(arguments, index, 1, {result})),
                OnInsertRows = (rows) =>
                    if isAccountRoot then accountRootWriteError() else TableAction.InsertRows(result, rows),
                OnDeleteRows = (selector) => TableAction.DeleteRows(Table.SelectRows(result, selector)),
                OnTestConnection = () => DataSource.TestConnection(S3.CheckConnection(effectiveUrl, roleArn))
            ]);

// ========== Resource Path Management ==========
// Preserve the stub's exact url[;roleArn] key. Normalizing bucket urls to the account endpoint would
// orphan credentials already saved against those bucket urls.
MakeResourcePath = (optional url as text, optional roleArn as text) as text =>
    let
        effectiveUrl = if (url <> null and url <> "") then url else AccountEndpoint,
        resourcePath = if (roleArn <> null and roleArn <> "") then effectiveUrl & ResourcePathSeparator & roleArn else effectiveUrl
    in
        resourcePath;

ParseResourcePath = (resourcePath as text) as list => Text.Split(resourcePath, ResourcePathSeparator);

// ========== DSR Validation ==========
S3.DsrOptions = (options) as record =>
    if options = null then []
    else if options is record then options
    else error Error.Record("DataSource.Error", Extension.LoadString("InvalidDsrOptions"));

// Credential discovery can regenerate a hierarchical DSR without its options. The address still names
// the mode; infer it only when the caller has not supplied HierarchicalNavigation explicitly.
S3.ResolveDsrOptions = (address as record, options) as record =>
    let
        supplied = S3.DsrOptions(options)
    in
        if not Record.HasFields(supplied, "HierarchicalNavigation")
            and (address[bucket]? <> null or address[path]? <> null or address[additionalPath]? <> null) then
            supplied & [HierarchicalNavigation = true]
        else
            supplied;

S3.ValidateDsrAddress = (dsr, options) as record =>
    let
        invalid = (fields as text) =>
            error Error.Record("DataSource.Error", Extension.LoadString("InvalidDsrAddress"), null, {fields}),
        address =
            if dsr is record and dsr[address]? is record then dsr[address]
            else invalid("address"),
        // additionalPath lists navigation names, as in SharePoint Folder and ADLS DSRs.
        // path is the older preview form: the same names joined with "/".
        supportedFields = {"url", "roleArn", "bucket", "key", "folderPath", "path", "additionalPath"},
        invalidFields = List.Select(
            Record.FieldNames(address),
            (field) =>
                let
                    fieldValue = Record.Field(address, field),
                    validType =
                        if field = "additionalPath" then
                            fieldValue = null
                                or (fieldValue is list
                                    and List.AllTrue(List.Transform(fieldValue,
                                        each _ is text and not Text.Contains(_, "/"))))
                        else
                            fieldValue is nullable text
                in
                    not List.Contains(supportedFields, field) or not validType
        ),
        hierarchical = IsHierarchicalNavigationEnabled(S3.ResolveDsrOptions(address, options)),
        url = address[url],
        bucket = address[bucket]?,
        key = address[key]?,
        folderPath = address[folderPath]?,
        path = address[path]?,
        additionalPath = address[additionalPath]?,
        hasPath = path <> null or additionalPath <> null,
        endpointBucket = if url = null or url = "" then null else S3.ParseHost(url)[Bucket]
    in
        if not Record.HasFields(address, "url") then invalid("url")
        else if not List.IsEmpty(invalidFields) then invalid(Text.Combine(invalidFields, ", "))
        else if path <> null and additionalPath <> null then invalid("path, additionalPath")
        else if (hierarchical and key <> null) or (not hierarchical and (bucket <> null or hasPath)) then
            error Error.Record("DataSource.Error", Extension.LoadString("InvalidDsrNavigationMode"))
        else if bucket <> null and not S3.IsValidBucketName(bucket) then invalid("bucket")
        else if folderPath <> null and key = null then invalid("folderPath")
        else if bucket <> null and endpointBucket <> null and bucket <> endpointBucket then
            error Error.Record("DataSource.Error", Extension.LoadString("DsrBucketMismatch"))
        else if hasPath and bucket = null and endpointBucket = null then
            error Error.Record("DataSource.Error", Extension.LoadString("DsrBucketRequired"))
        else
            address;

// ========== Data Source Definitions ==========
AmazonS3 = [
    Type = "Custom",
    MakeResourcePath = MakeResourcePath,
    ParseResourcePath = ParseResourcePath,
    TestConnection = (resourcePath as text) => {"AmazonS3.Storage"} & ParseResourcePath(resourcePath),
    Authentication = [
        UsernamePassword = [
            Label = Extension.LoadString("AmazonS3AccessKeyLabel"),
            UsernameLabel = Extension.LoadString("AmazonS3AccessKeyIdLabel"),
            PasswordLabel = Extension.LoadString("AmazonS3SecretAccessKeyLabel")
        ],
        Aad = [
            AuthorizationUri = "https://login.microsoftonline.com/common/oauth2/authorize",
            Resource = "https://analysis.windows.net/powerbi/connector/AmazonS3"
        ]
    ],
    Label = Extension.LoadString("DataSourceLabel"),

    DSRHandlers = [
        #"amazons3" = [
            // The host passes Storage's arguments positionally before navigation.
            GetDSR = (optional url, optional roleArn, optional options, optional navigation) =>
                let
                    safeOptions = Record.RemoveFields(S3.DsrOptions(options), {"SessionToken"}, MissingField.Ignore),
                    hierarchical = IsHierarchicalNavigationEnabled(safeOptions),
                    invalidNavigation = () =>
                        error Error.Record("DataSource.Error", Extension.LoadString("InvalidDsrNavigation")),
                    steps =
                        if navigation = null then {}
                        else if navigation is list then navigation
                        else invalidNavigation(),
                    pairs = List.Split(steps, 2),
                    validPairs = Number.Mod(List.Count(steps), 2) = 0
                        and List.AllTrue(List.Transform(List.Positions(pairs), (index) =>
                            let
                                pair = pairs{index},
                                selector = pair{0},
                                allowedFields = if hierarchical then {"Name"} else {"Name", "Folder Path"}
                            in
                                selector is record
                                    and selector[Name]? is text
                                    and List.IsEmpty(List.Difference(Record.FieldNames(selector), allowedFields))
                                    and (not Record.HasFields(selector, "Folder Path") or selector[Folder Path] is text)
                                    and (pair{1} = "Content" or (hierarchical and index = 0 and pair{1} = "Data"))
                                    and (not hierarchical or not Text.Contains(selector[Name], "/"))
                        )),
                    checkedPairs =
                        if not validPairs or (not hierarchical and List.Count(pairs) > 1) then invalidNavigation()
                        else pairs,
                    endpointBucket =
                        if not hierarchical or url = null or url = "" then null
                        else S3.ParseHost(url)[Bucket],
                    // Read the old leading [Data] step, but emit only [Content] in new formulas.
                    hasBucketStep = hierarchical and not List.IsEmpty(checkedPairs)
                        and (endpointBucket = null or checkedPairs{0}{1} = "Data"),
                    bucket =
                        if not hierarchical then null
                        else if hasBucketStep then checkedPairs{0}{0}[Name]
                        else endpointBucket,
                    key = if hierarchical or List.IsEmpty(checkedPairs) then null else checkedPairs{0}{0}[Name],
                    folderPath = if key = null then null else checkedPairs{0}{0}[Folder Path]?,
                    segments =
                        if not hierarchical then {}
                        else List.Transform(List.Skip(checkedPairs, if hasBucketStep then 1 else 0), each _{0}[Name]),
                    additionalPath =
                        if List.Count(segments) > FormulaPathDepth then
                            error Error.Record("DataSource.Error", Extension.LoadString("PathTooDeepForFormula"))
                        else if List.IsEmpty(segments) then null
                        else segments,
                    address = [url = url]
                        & (if roleArn <> null then [roleArn = roleArn] else [])
                        & (if bucket <> null then [bucket = bucket] else [])
                        & (if key <> null then [key = key] else [])
                        & (if folderPath <> null then [folderPath = folderPath] else [])
                        & (if additionalPath <> null then [additionalPath = additionalPath] else [])
                in
                    {[protocol = "amazons3", address = S3.ValidateDsrAddress([address = address], safeOptions)], safeOptions},
            // Static discovery accepts only the Storage call, if, variables and item lookups.
            // Compute outside the returned expression and emit a fixed-depth lookup chain.
            GetFormula = (dsr, optional options) =>
                let
                    address = S3.ValidateDsrAddress(dsr, options),
                    effectiveOptions = S3.ResolveDsrOptions(address, options),
                    url = address[url],
                    roleArn = Record.FieldOrDefault(address, "roleArn", null),
                    bucket = Record.FieldOrDefault(address, "bucket", null),
                    key = Record.FieldOrDefault(address, "key", null),
                    folderPath = Record.FieldOrDefault(address, "folderPath", null),
                    path = Record.FieldOrDefault(address, "path", null),
                    additionalPath = Record.FieldOrDefault(address, "additionalPath", null),
                    endpointBucket = if url = null or url = "" then null else S3.ParseHost(url)[Bucket],
                    navigateBucket = bucket <> null and endpointBucket = null,
                    // Older preview DSRs stored slash-separated logical names, not URI-encoded paths.
                    segments =
                        if additionalPath <> null then additionalPath
                        else if path = null then {}
                        else Text.Split(path, "/"),
                    // Walking only the first FormulaPathDepth segments would regenerate a formula
                    // pointing at the wrong folder, so refuse rather than truncate.
                    walked =
                        if List.Count(segments) > FormulaPathDepth then
                            error Error.Record("DataSource.Error", Extension.LoadString("PathTooDeepForFormula"))
                        else
                            segments,
                    s0 = walked{0}?, s1 = walked{1}?, s2 = walked{2}?, s3 = walked{3}?,
                    s4 = walked{4}?, s5 = walked{5}?, s6 = walked{6}?, s7 = walked{7}?
                in
                    () =>
                        let
                            source = AmazonS3.Storage(url, roleArn, effectiveOptions),
                            p0 = if navigateBucket then source{[Name = bucket]}[Content] else source,
                            // Older DSRs have only key. Preserve their strict lookup: ambiguous names
                            // must error rather than silently selecting a file from an arbitrary folder.
                            k0 =
                                if key = null then p0
                                else if folderPath = null then p0{[Name = key]}[Content]
                                else p0{[Name = key, Folder Path = folderPath]}[Content],
                            p1 = if s0 = null then k0 else k0{[Name = s0]}[Content],
                            p2 = if s1 = null then p1 else p1{[Name = s1]}[Content],
                            p3 = if s2 = null then p2 else p2{[Name = s2]}[Content],
                            p4 = if s3 = null then p3 else p3{[Name = s3]}[Content],
                            p5 = if s4 = null then p4 else p4{[Name = s4]}[Content],
                            p6 = if s5 = null then p5 else p5{[Name = s5]}[Content],
                            p7 = if s6 = null then p6 else p6{[Name = s6]}[Content],
                            p8 = if s7 = null then p7 else p7{[Name = s7]}[Content]
                        in
                            p8,
            GetFriendlyName = (dsr) => "Amazon S3"
        ]
    ]
];

// ========== Publish Definitions ==========
AmazonS3.Publish = [
    Beta = true,
    Category = "Other",
    ButtonText = {Extension.LoadString("FormulaTitle"), Extension.LoadString("FormulaHelp")},
    SourceImage = AmazonS3.Icons,
    SourceTypeImage = AmazonS3.Icons,
    NavigationStepName = "Navigation"
];

// ========== Icons ==========
AmazonS3.Icons = [
    Icon16 = {
        Extension.Contents("AmazonS316.png"),
        Extension.Contents("AmazonS320.png"),
        Extension.Contents("AmazonS324.png"),
        Extension.Contents("AmazonS332.png")
    },
    Icon32 = {
        Extension.Contents("AmazonS332.png"),
        Extension.Contents("AmazonS348.png"),
        Extension.Contents("AmazonS364.png"),
        Extension.Contents("AmazonS380.png")
    }
];
