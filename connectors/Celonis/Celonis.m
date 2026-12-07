[Version="3.0.1"]
section Celonis;

// The app key is provided through the Power BI Credential Manager

// Api Endpoints
CELONIS_EMS_SERVICE_ENDPOINT = "/pbi-service";
API_VERSION = "/api/v1";
SPACES_ENDPOINT = CELONIS_EMS_SERVICE_ENDPOINT & API_VERSION & "/spaces";
KNOWLEDGE_MODEL_ENDPOINT = CELONIS_EMS_SERVICE_ENDPOINT & API_VERSION & "/knowledge-models";
PACKAGE_ENDPOINT = CELONIS_EMS_SERVICE_ENDPOINT & API_VERSION & "/packages";
PACKAGE_BY_PACKAGE_KEY = PACKAGE_ENDPOINT & "/by-package-key";
PACKAGE_BY_SPACE_ID = PACKAGE_ENDPOINT & "/by-space-id";
EXPORT_START_ENDPOINT = CELONIS_EMS_SERVICE_ENDPOINT & API_VERSION & "/export";
EXPORT_STATUS_ENDPOINT = EXPORT_START_ENDPOINT & "/status";
EXPORT_DOWNLOAD_ENDPOINT = EXPORT_START_ENDPOINT & "/download";

// Export Status
EXPORT_STATUS_RUNNING = "RUNNING";
EXPORT_STATUS_DONE = "DONE";

TOKEN_URL_POSTFIX = "/oauth2/token";

// Data Source Kind description
Celonis = [
    TestConnection = (dataSourcePath) => {"Celonis.Navigation", dataSourcePath},
    Authentication = [
        UsernamePassword = [Label="OAuth Client Credentials", UsernameLabel = "Client Id", PasswordLabel = "Client Secret"]
    ],
    Label = Extension.LoadString("DataSourceLabel")
];

// Data Source UI publishing description
Celonis.Publish = [
    Beta = false,
    Category = "Other",
    ButtonText = { Extension.LoadString("ButtonTitle"), Extension.LoadString("ButtonHelp") },
    LearnMoreUrl = "https://docs.celonis.com/en/ems-connector-for-power-bi.html",
    SourceImage = Celonis.Icons,
    SourceTypeImage = Celonis.Icons
];

Celonis.Icons = [
    Icon16 = { Extension.Contents("Celonis16.png"), Extension.Contents("Celonis20.png"), Extension.Contents("Celonis24.png"), Extension.Contents("Celonis32.png") },
    Icon32 = { Extension.Contents("Celonis32.png"), Extension.Contents("Celonis40.png"), Extension.Contents("Celonis48.png"), Extension.Contents("Celonis64.png") }
];

// The primary data source type for the Celonis connector. Will be used in calls to `Value.ReplaceType`.
CelonisType = type function (
    URL as (Uri.Type meta [
        Documentation.FieldCaption = "Celonis URL",
        Documentation.FieldDescription = "Enter your team's Celonis EMS URL.",
        Documentation.SampleValues = {"https://team.eu-1.celonis.cloud"}
    ])
    ) as table meta [Documentation.Name = "Celonis EMS"];


[DataSource.Kind="Celonis", Publish="Celonis.Publish"]
shared Celonis.Navigation = Value.ReplaceType(Spaces, CelonisType);

[DataSource.Kind="Celonis"]
shared Celonis.KnowledgeModels = Value.ReplaceType(KnowledgeModels, CelonisType);

KnowledgeModels = (URL as text) => 
    let
        // Disable ValidateUrlScheme for local development
        URL = ValidateUrlScheme(URL),
        baseUrl = GetCelonisEMSUrl(URL),
        knowledgeModelUrl = baseUrl & KNOWLEDGE_MODEL_ENDPOINT,
        auth = buildAuthorization(baseUrl, knowledgeModelUrl),
        response = doRequest(baseUrl, knowledgeModelUrl, auth),
        data = Json.Document(response[result]),
        table = Table.FromList(data, Splitter.SplitByNothing(), null, {"Column1"}, ExtraValues.Error),
        assets = Table.ExpandRecordColumn(table, "Column1", {"name", "rootWithKey"}, {"Name", "Key"}),
        add1 = Table.AddColumn(assets, "Data", each Records(baseUrl, [Key], response[authorization])),
        add2 = Table.AddColumn(add1, "ItemKind", each "Dimension"),
        add3 = Table.AddColumn(add2, "ItemName", each "Knowledge Model"),
        add4 = Table.AddColumn(add3, "IsLeaf", each false),
        nodes = Table.ToNavigationTable(add4, {"Key"}, "Name", "Data", "ItemKind", "ItemName", "IsLeaf")
    in
        nodes;

Spaces = (URL as text) as table=> 
    let
        // Disable ValidateUrlScheme for local development
        URL = ValidateUrlScheme(URL),
        baseUrl = GetCelonisEMSUrl(URL),
        spaceUrl = baseUrl & SPACES_ENDPOINT,
        authorization = buildAuthorization(baseUrl, spaceUrl),
        r = doRequest(baseUrl, spaceUrl, authorization),
        newAuth = r[authorization],
        data = Json.Document(r[result]),
        table = Table.FromList(data, Splitter.SplitByNothing(), {"Column1"}, null, ExtraValues.Error),
        expandedTable = Table.ExpandRecordColumn(table, "Column1", {"name", "id"}, {"Name", "Id"}),
        add1 = Table.AddColumn(expandedTable, "Data", each Space(baseUrl, [Id], newAuth)),
        add2 = Table.AddColumn(add1, "ItemKind", each "Folder"),
        add3 = Table.AddColumn(add2, "ItemName", each "Package"),
        add4 = Table.AddColumn(add3, "IsLeaf", each false),
        nodes = Table.ToNavigationTable(add4, {"Id"}, "Name", "Data", "ItemKind", "ItemName", "IsLeaf")
    in
        nodes;

Space = (baseUrl as text, spaceId as text, authorization as text) as table =>
    let 
        url = baseUrl & PACKAGE_BY_SPACE_ID & "/" & spaceId,
        r = doRequest(baseUrl, url, authorization),
        auth = r[authorization],
        data = Json.Document(r[result]),
        table = Table.FromList(data, Splitter.SplitByNothing(), {"Column1"}, null, ExtraValues.Error),
        expandedTable = Table.ExpandRecordColumn(table, "Column1", {"name", "key", "nodeType", "assetType", "rootWithKey", "parentNodeKey"}, {"Name", "Key", "NodeType", "AssetType", "RootWithKey", "ParentNodeKey"}),
        filteredTable = Table.SelectRows(expandedTable, each [NodeType] = "PACKAGE"),
        add1 = Table.AddColumn(filteredTable, "Data", each Nodes(baseUrl, [Key], auth)),
        add2 = Table.AddColumn(add1, "ItemKind", each "Database"),
        add3 = Table.AddColumn(add2, "ItemName", each "Package"),
        add4 = Table.AddColumn(add3, "IsLeaf", each false),
        nodes = Table.ToNavigationTable(add4, {"Key"}, "Name", "Data", "ItemKind", "ItemName", "IsLeaf")
    in
        nodes;

Nodes = (baseUrl as text, rootKey as text, authorization as text) as table => 
    let
        url = baseUrl & PACKAGE_BY_PACKAGE_KEY & "/" & rootKey,
        r = doRequest(baseUrl, url, authorization),
        newAuth = r[authorization],
        data = Json.Document(r[result]),
        table = Table.FromList(data, Splitter.SplitByNothing(), {"Column1"}, null, ExtraValues.Error),
        _assets = Table.ExpandRecordColumn(table, "Column1", {"name", "key", "nodeType", "assetType", "rootWithKey", "parentNodeKey"}, {"Name", "Key", "NodeType", "AssetType", "RootWithKey", "ParentNodeKey"}),
        assets = Table.SelectRows(_assets, each [NodeType] = "FOLDER" or [AssetType] = "SEMANTIC_MODEL"),
        tree = Tree(baseUrl, assets, rootKey, newAuth)
    in
        tree;

Tree = (baseUrl as text, assets as table, rootKey as text, authorization as text) as table =>
    let
        folderAssets = Table.SelectRows(assets, each [ParentNodeKey] = rootKey),
        add1 = Table.AddColumn(folderAssets, "Data", 
            each 
                if [NodeType] = "FOLDER" then Tree(baseUrl, assets, [Key], authorization)
                else if [AssetType] = "SEMANTIC_MODEL" then Records(baseUrl, [RootWithKey], authorization)
                else null
        ),
        add2 = Table.AddColumn(add1, "ItemKind", each if [NodeType] = "FOLDER" then "Folder" else "View"),
        add3 = Table.AddColumn(add2, "ItemName", each if [NodeType] = "FOLDER" then "Folder" else "Table"),
        add4 = Table.AddColumn(add3, "IsLeaf", each false),
        nodes = Table.ToNavigationTable(add4, {"Key"}, "Name", "Data", "ItemKind", "ItemName", "IsLeaf")
    in
        nodes;

Records = (baseUrl as text, analysisKey as text, authorization as text) as table => 
    let
        url = baseUrl & KNOWLEDGE_MODEL_ENDPOINT & "/" & analysisKey,
        r = doRequest(baseUrl, url, authorization, null, {500, 401, 404}),
        response = r[result],
        auth = r[authorization],

        responseMetadata = Value.Metadata(response),
        responseMetadataResponseCode = responseMetadata[Response.Status],
        data = Json.Document(response),

        records = 
        if responseMetadataResponseCode = 404 
            then error Error.Record(data[reason], data[message], data[detail]) 
            else data[layer][records],

        datasetId = data[layer][dataModelId],
        table = Table.FromList(records, Splitter.SplitByNothing(), null, {"Column1"}, ExtraValues.Error),
        expandedTable = Table.ExpandRecordColumn(table, "Column1", {"displayName", "id", "identifier", "attributes", "autoGenerated"}, {"Name", "Key", "identifier", "attributes", "autoGenerated"}),
        add1 = Table.AddColumn(expandedTable, "Data", each Celonis.Record(baseUrl, analysisKey, [Key], datasetId, auth)),
        add2 = Table.AddColumn(add1, "ItemKind", each 
                                                        if [autoGenerated] = true then "Table"
                                                        else "Record"),
        add3 = Table.AddColumn(add2, "ItemName", each "Table"),
        add4 = Table.AddColumn(add3, "IsLeaf", each true),
        nodes = Table.ToNavigationTable(add4, {"Key"}, "Name", "Data", "ItemKind", "ItemName", "IsLeaf")
    in
        nodes;

// Celonis specific implementation of `Table.View` to model a Knowledge Model Record.
Celonis.Record = (baseUrl as text, rootKey as text, recordKey as text, datasetId as text, authorization) as table =>
    let
        View = (state as record) => Table.View(null, [
            GetType = () => Value.Type(Record(baseUrl, rootKey, recordKey, datasetId, authorization, 1)),
        
            GetRows = () =>
                let
                    limit = if state[Top]? <> null then state[Top] else null,
                    offset = if state[Skip]? <> null then state[Skip] else null,
                    tab = Record(baseUrl, rootKey, recordKey, datasetId, authorization, limit, offset)
                in
                    tab,

            OnTake = (count as number) =>
                let
                    newState = state & [ Top = count ]
                in
                    @View(newState),

            OnSkip = (count as number) =>
                let
                    newState = state & [ Skip = count ]
                in
                    @View(newState)
        ])
    in
        View([]);

Record = (
    baseUrl as text, analysisKey as text, recordKey as text, datasetId as text, authorization as text,
    optional limit as number, optional offset as number
) =>
    let
        url = baseUrl & EXPORT_START_ENDPOINT & "/" & analysisKey & "/" & recordKey & "/" & datasetId,
        __params = [],
        _params = if limit <> null then __params & [queryLimit=Number.ToText(limit)] else __params,
        params = if offset <> null then _params & [queryOffset=Number.ToText(offset)] else _params,
        r = doRequest(baseUrl, url, authorization, params, {500, 401, 404}, [], true),
        auth = r[authorization],
        startExportResponse = r[result],
        startExportResponseMetadata = Value.Metadata(startExportResponse),
        startExportResponseCode = startExportResponseMetadata[Response.Status],
        status = Json.Document(startExportResponse),

        response =
        if startExportResponseCode = 404 
            then error Error.Record(status[reason], status[message], status[detail]) 
            else if status[exportStatus] = EXPORT_STATUS_RUNNING
                then WaitForExportDone(baseUrl, datasetId, status[id], auth)
                else [result = status, authorization = auth],

        data = 
        if response[result][exportStatus] <> EXPORT_STATUS_RUNNING
            then DownloadParquet(baseUrl, baseUrl & EXPORT_DOWNLOAD_ENDPOINT & "/" & datasetId & "/" & response[result][id], response[result][exportChunks], response[authorization])
            else response[result]
    in
        data;

// Helper which retries checking the export status, until it is done
WaitForExportDone = (baseUrl as text, datasetId as text, jobId as text, authorization as text) =>
    let
        url = baseUrl & EXPORT_STATUS_ENDPOINT & "/" & datasetId & "/" & jobId,
        r = doRequest(baseUrl, url, authorization, null, {404}, null, true),
        response = r[result],
        auth = r[authorization],
        responseMetadata = Value.Metadata(response),
        responseCode = responseMetadata[Response.Status],
        status = Json.Document(response)
    in
        // 404 will be returned when data-model is not loaded
        if responseCode = 404
            then error Error.Record(status[reason], status[message], status[detail])
        else if status[exportStatus] = EXPORT_STATUS_RUNNING
            then WaitForExportDone(baseUrl, datasetId, jobId, auth)   // already returns [result, authorization]
        else [result = status, authorization = auth];

DownloadParquet = (baseUrl as text, url as text, numChunks as number, authorization as text) =>
    if numChunks > 1
        then DownloadChunkedParquet(baseUrl, url, numChunks, authorization)
        else GetChunk(baseUrl, url, authorization)[data];

DownloadChunkedParquet = (baseUrl as text, url as text, numChunks as number, authorization as text) =>
    let
        chunks = List.Accumulate(List.Numbers(0, numChunks), [data = {}, authorization = authorization], (state, i) =>
            let
                chunk = GetChunk(baseUrl, url & "/" & Number.ToText(i), state[authorization])
            in
                [data = state[data] & {chunk[data]}, authorization = chunk[authorization]]),
        data = Table.Combine(chunks[data])
    in
        data;

GetChunk = (baseUrl as text, url as text, authorization as text) =>
    let
        r = doRequest(baseUrl, url, authorization),
        response = r[result],
        data = Parquet.Document(Binary.Buffer(response))
    in
        [data = data, authorization = r[authorization]];

// Helper to choose the authentication method by user input and request token for clientCredentials
buildAuthorization = (baseUrl as text, optional url, optional forceRefresh as logical) =>
    let
        useAppKeyAuth = UseAppKeyAuth(),
        useClientCredentials = UseClientCredentials(),
        appKey = if useAppKeyAuth 
                 then Extension.CurrentCredential()[Key] 
                 else if useClientCredentials 
                    then TokenMethod(Extension.CurrentCredential()[Username], Extension.CurrentCredential()[Password], baseUrl, "pbi-connector", forceRefresh)[access_token]
                    else Extension.CurrentCredential()[access_token],
        
        testUrl = if url <> null then url else baseUrl,
        keyType = if useAppKeyAuth then GetKeyType(testUrl, appKey) else "Bearer "
    in
        keyType & appKey;

// Helper to check if authentication method is 'apiKey'
UseAppKeyAuth = () => 
    let 
        UseAppKey = Extension.CurrentCredential()[AuthenticationKind] = "Key"
    in
        UseAppKey;

// Helper to check if authentication method is 'clientCredentials'
UseClientCredentials = () =>
    let
        useClientCredentials = Extension.CurrentCredential()[AuthenticationKind] = "UsernamePassword"
    in 
        useClientCredentials;

// Helper to check for AppKey or PersonalApi Key
GetKeyType = (url as text, appKey as text) =>
    let
        response = Web.Contents(url, [Headers=[
            #"Content-Type" = "application/json",
            Authorization = "AppKey " & appKey
        ], ManualStatusHandling = {401}, IsRetry = true]),
        responseMetadata = Value.Metadata(response),
        responseCode = responseMetadata[Response.Status],
        keyType = if responseCode = 401 then "Bearer " 
                                        else "AppKey "
    in
        keyType;

// Retry internal server errors and allow one client-credentials renewal after a 401.
// Set bypassCache to true for calls whose response changes between identical requests (export start/status),
// otherwise Power Query returns the cached response of the first call.
doRequest = (baseUrl as text, url as text, authorization, optional params, optional manualStatusHandling, optional content, optional bypassCache as logical) =>
    let
        skipCache = bypassCache = true,
        // Handle authentication and permission failures separately from transient server errors.
        manualStatus = List.Distinct({500, 401, 403} & (if manualStatusHandling <> null then manualStatusHandling else {})),
        queryParams = if params <> null then params else [],
        newContent = if content <> null then Json.FromValue(content) else null,
        waitForResult = Value.WaitFor(
            (iteration, authState) =>
                let
                    result = Web.Contents(url, [
                        Content = newContent,
                        Query = queryParams,
                        ManualCredentials = true,
                        ManualStatusHandling = manualStatus,
                        // IsRetry = bypass Power Query's response cache (it does not retry), the name is misleading, it comes from Microsoft’s Web.Contents API.
                        IsRetry = skipCache or iteration > 0,
                        Timeout = #duration(0, 0, 3, 0),
                        Headers = [
                            #"Content-Type" = "application/json",
                            Authorization = authState[value]
                        ]
                    ]),
                    status = Value.Metadata(result)[Response.Status],
                    newAuth = if status = 401 then [value = buildAuthorization(baseUrl, null, true), renewed = true] else authState,
                    actualResult = if status = 403 then
                        error Error.Record("AccessDenied", "The resource API denied access. Check the pbi-connector scope, resource permissions, and Power BI feature access.", [Status = status, Url = url])
                        else if status = 500 or status = 401 then null else result
                in
                    if status = 401 and (authState[renewed] or not UseClientCredentials()) then
                        error Error.Record("AuthenticationFailed", "The resource API rejected the access credentials. A 401 response does not necessarily mean the token expired.", [Status = status, Url = url])
                    else [
                        result=actualResult,
                        authorization = newAuth
                    ],
            (iteration) => #duration(0, 0, 0, Number.Power(2, iteration)),
            [value = authorization, renewed = false],
            5)
    in
        if waitForResult[result] = null then
            error "Value.WaitFor() Failed after multiple retry attempts"
        else
            [result = waitForResult[result], authorization = waitForResult[authorization][value]];

// Helper function to identify the celonis cluster baseurl 
GetCelonisEMSUrl = (url as text) as text => 
    let
        // Enable for local development to use another port e.g. 9010
        //_url = if Uri.Parts(url)[Port] <> 80 then Uri.Parts(url)[Scheme] & "://" & Uri.Parts(url)[Host] & ":" & Number.ToText(Uri.Parts(url)[Port]) else Uri.Parts(url)[Scheme] & "://" & Uri.Parts(url)[Host] 
        _url = Uri.Parts(url)[Scheme] & "://" & Uri.Parts(url)[Host] & ":" & Number.ToText(Uri.Parts(url)[Port])
    in
        _url;

ValidateUrlScheme = (url as text) as text => if (Uri.Parts(url)[Scheme] <> "https") then error "Url scheme must be HTTPS" else url;

TokenMethod = (clientId, clientSecret, baseUrl, scopes, optional forceRefresh as logical) =>
    let
        secret = [client_secret = clientSecret],
        scope = [scope = scopes],
        query = scope 
            & secret
            & [
                client_id = clientId,
                grant_type = "client_credentials"
            ],
        // Set this if your API returns a non-2xx status for login failures
        ManualHandlingStatusCodes = {400, 401, 403},
        Response = Web.Contents(
            baseUrl & TOKEN_URL_POSTFIX,
            [
                ManualCredentials = true,
                // Reuse matching token responses within Power Query's cache scope on initial acquisition.
                // A 401 forces a fresh token; separate service queries may have separate caches.
                // IsRetry = bypass Power Query's response cache (it does not retry), the name is misleading, it comes from Microsoft’s Web.Contents API.
                IsRetry = forceRefresh = true,
                Content = Text.ToBinary(Uri.BuildQueryString(query)),
                Headers = [
                    #"Content-type" = "application/x-www-form-urlencoded",
                    #"Accept" = "application/json"
                ],
                ManualStatusHandling = ManualHandlingStatusCodes
            ]
        ),
        status = Value.Metadata(Response)[Response.Status],
        // Check status even when a proxy returns a non-OAuth or non-JSON error body.
        parsed = try Json.Document(Response) otherwise null,
        Parts = if Value.Is(parsed, type record) then parsed else [],
        // Raw OAuth fields go into the error detail for support; user messages stay plain.
        errorCode = Parts[error]?,
        errorDescription = Parts[error_description]? ?? Parts[message]?,
        errorDetail = [Status = status, error = errorCode, error_description = errorDescription],
        failedResponse = status < 200 or status >= 300 or errorCode <> null,
        accessToken = Parts[access_token]?
    in
        // A failed initial response may be cached. Recheck it once against the server.
        // Explicit renewal already bypasses the cache and must not retry credentials.
        if failedResponse and forceRefresh <> true then
            @TokenMethod(clientId, clientSecret, baseUrl, scopes, true)
        else if not failedResponse then
            if Value.Is(accessToken, type text) and Text.Length(accessToken) > 0 then Parts
            else error Error.Record(
                "TokenRequestFailed",
                "Celonis returned an invalid sign-in response without a usable access token. Please try again, and if it keeps happening, contact your Celonis administrator.",
                errorDetail)
        else if errorCode = "invalid_client" then
            // Wrong client id / secret or Celonis URL: ask Power BI to collect credentials again
            error Extension.CredentialError(
                Credential.AccessDenied,
                "We couldn't sign in to Celonis. Check that the client ID, client secret, and Celonis URL are correct, then try again.",
                errorDetail)
        else if errorCode = "invalid_scope" then
            // Client is valid, but the scope the connector requests isn't configured for it in Celonis
            error Error.Record(
                "TokenRequestFailed",
                "This OAuth client is missing the scope needed for Power BI. Please select the correct scope for the client in Celonis, or contact your Celonis administrator.",
                errorDetail)
        else if errorCode = "unsupported_grant_type" then
            // Client isn't set up for the client-credentials sign-in the connector uses
            error Error.Record(
                "TokenRequestFailed",
                "This OAuth client can't be used to sign in from Power BI. Please use a client set up for app (client ID and secret) access in Celonis.",
                errorDetail)
        else if errorCode = null then
            error Error.Record(
                "TokenRequestFailed",
                "Celonis rejected the sign-in request (HTTP " & Text.From(status) & "). Check your Celonis URL and network access policies, or contact your Celonis administrator.",
                errorDetail)
        else
            // Any other token error: keep the OAuth code visible so the user and support can report it
            error Error.Record(
                "TokenRequestFailed",
                "Celonis rejected the sign-in request (" & errorCode & "). Please try again, and if it keeps happening, contact your Celonis administrator.",
                errorDetail);

// Load common library functions
// TEMPORARY WORKAROUND until we're able to reference other M modules
Extension.LoadFunction = (name as text) =>
    let
        binary = Extension.Contents(name),
        asText = Text.FromBinary(binary)
    in
        Expression.Evaluate(asText, #shared);

Value.WaitFor = (producer as function, interval as function, authorization, optional count as number) as any =>
    let
        list = List.Generate(
            () => {0, [result=null, authorization=authorization]},
            (state) => state{0} <> null and (count = null or state{0} <= count),
            (state) => if state{1}[result] <> null then {null, state{1}} else {1 + state{0}, Function.InvokeAfter(() => producer(state{0}, state{1}[authorization]), interval(state{0}))},
            (state) => state{1})
    in
        List.Last(list);

Table.ToNavigationTable = Extension.LoadFunction("Table.ToNavigationTable.pqm");
