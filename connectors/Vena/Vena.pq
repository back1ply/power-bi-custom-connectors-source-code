// This file contains the Data Connector logic for the Vena connector

// Version Information for Microsoft certification and easy tracking
[Version = "1.2.0"]

// Connector Metadata
// Version: 1.2.0
// Description: This connector retrieves data from Vena, providing access to your data via Power BI.

section Vena;

pbic_version = "1.2.0";  // The version used by the connector internally

// Vena.Contents is kept for backward compatibility with existing reports.
// New reports should use Vena.Contents2, which appears in the Get Data dialog.
[DataSource.Kind="Vena"]
shared Vena.Contents = Value.ReplaceType(VenaImpl, VenaInputs);

// Vena.Contents2 is the primary function for new connections.
// It uses an options record so future parameters can be added without changing the function signature.
[DataSource.Kind="Vena", Publish="Vena.Publish"]
shared Vena.Contents2 = Value.ReplaceType(VenaImpl2, VenaInputs2);

// Defines the inputs for the legacy Vena.Contents function
VenaInputs = type function (
    source as (type text meta [
        Documentation.FieldCaption = "Source Region",
        Documentation.FieldDescription = "To find your region, log into vena.io and view the region listed in the URL. For example, the region in ""https://us2.vena.io"" is us2.",
        Documentation.SampleValues = { "Enter your region (us1, us2, etc.)" }
    ]),
    optional modelQuery as (type text meta [
        Documentation.FieldCaption = "Model Query",
        Documentation.FieldDescription = "MQL Query For Your Hierarchies/Intersections.            " 
                                          & "Leaving This Field Blank Will Retrieve All Members And Intersections.",
        Documentation.SampleValues = { "dimension(...)" }
    ]),
    optional apiVersion as (type text meta [
        Documentation.FieldCaption = "Endpoint version",
        Documentation.FieldDescription = "The format you want to pull Vena data in.  V2 now includes operators.",
        Documentation.AllowedValues = { "v1", "v2" },
        Documentation.SampleValues = { "Select an endpoint version" }
    ]))
    as table meta [
        Documentation.Name = "Vena " & pbic_version,
        Documentation.LongDescription = "Vena"
    ];


// Defines the inputs for the new Vena.Contents2 function.
// The options record allows adding new parameters in the future without changing the function signature,
// which avoids Power BI treating the data source as dynamic when the connector is updated.
VenaInputs2 = type function (
    source as (type text meta [
        Documentation.FieldCaption = "Source Region",
        Documentation.FieldDescription = "To find your region, log into vena.io and view the region listed in the URL. For example, the region in ""https://us2.vena.io"" is us2.",
        Documentation.SampleValues = { "Enter your region (us1, us2, etc.)" }
    ]),
    optional options as (type nullable [
        optional modelQuery = (type text meta [
            Documentation.FieldCaption = "Model Query",
            Documentation.FieldDescription = "MQL Query For Your Hierarchies/Intersections.            " 
                                            & "Leaving This Field Blank Will Retrieve All Members And Intersections.",
            Documentation.SampleValues = { "dimension(...)" }
        ]),
        optional apiVersion = (type text meta [
            Documentation.FieldCaption = "Endpoint version",
            Documentation.FieldDescription = "The format you want to pull Vena data in.  V2 now includes operators.",
            Documentation.AllowedValues = { "v1", "v2" },
            Documentation.SampleValues = { "Select an endpoint version" }
        ]),
        optional includeTextIntersections = (type text meta [
            Documentation.FieldCaption = "Include Text Intersections",
            Documentation.FieldDescription = "Selecting Include adds two new columns to the table: Text Values and Value Type.",
            Documentation.AllowedValues = { "Include", "Exclude" },
            Documentation.SampleValues = { "Select an option" }
        ])          
    
    ] meta [
        Documentation.FieldCaption = "Options",
        Documentation.FieldDescription = "Optional configuration record. Supported fields: modelQuery (text), apiVersion (text: v1/v2), includeTextIntersections (text: Include/Exclude)."
    ]))
    as table meta [
        Documentation.Name = "Vena " & pbic_version,
        Documentation.LongDescription = "Vena"
    ];

VenaImpl2 = (source as text, optional options as record) as table =>
    let
        GetOption = (fieldName as text) as any =>
            if options = null then null
            else if Record.HasFields(options, fieldName) then Record.Field(options, fieldName)
            else null,

        modelQuery = GetOption("modelQuery"),
        apiVersionRaw = GetOption("apiVersion"),
        includeTextIntersectionsRaw = GetOption("includeTextIntersections"),

        normalizedSource =
            if Text.StartsWith(source, "http", Comparer.OrdinalIgnoreCase) then
                source
            else
                "https://" & Text.Remove(source, {" "}) & ".vena.io",

        VenaBasic =
        let
            Credentials = Extension.CurrentCredential(),
            apiUser = Credentials[Username],
            apiKey = Credentials[Password],
            b64 = Binary.ToText(Text.ToBinary(apiUser & ":" & apiKey), BinaryEncoding.Base64)
        in
            "Basic " & b64,

        apiVersion = if apiVersionRaw = "v1" or apiVersionRaw = "v2" then apiVersionRaw else "",
        showTextIntersections = includeTextIntersectionsRaw = "Include",

        CodeDTO = CodeDTO.Fetch(),
        Main = Expression.Evaluate(CodeDTO[Main.pqm], #shared),
        Utils = Expression.Evaluate(CodeDTO[Utils.pqm], #shared),

        result =
        let
            keyParam = let
                Credentials = Extension.CurrentCredential(),
                originalString = Credentials[Username],
                splitString = Text.Split(originalString, "."),
                delimiterCount = List.Count(splitString) - 1,
                extractedString =
                    if delimiterCount = 0 then
                        // Case where there's no delimiter
                        originalString
                    else
                        // Case with multiple delimiters, choose the tenant ID (the second part)
                        // apiUser format: {user ID}.{tenant ID}
                        List.Last(splitString)
            in
                extractedString,

            // Get the Split Auth token from the splitConfig API
            authToken =
                let
                    splitConfigURL = normalizedSource & "/api/splitConfig",
                    headers = [
                        Accept = "application/json"
                    ],

                    response = try Web.Contents(splitConfigURL, [Headers = headers, IsRetry = true]) otherwise null,

                    token =
                        if response = null then
                            ""
                        else
                            try
                                let
                                    responseText = Text.FromBinary(response),
                                    parsedResponse = Json.Document(responseText),
                                    tokenValue = parsedResponse[token]
                                in
                                    tokenValue
                            otherwise ""
                in
                    token,

            headers = [
                Accept = "application/json",
                Authorization = authToken
            ],

            // Helper to call the Split evaluator for a given flag
            SplitEvaluatorClient.GetTreatmentWithConfig = (splitFlag as text) =>
            let
                response = try Web.Contents(
                    normalizedSource,
                    [
                        Headers = headers,
                        RelativePath = "/split-evaluator/client/get-treatment-with-config",
                        Query = [
                            #"split-name" = splitFlag
                        ],
                        CredentialQuery = [
                            key = keyParam
                        ],
                        IsRetry = true
                    ]
                ) otherwise null
            in
                response,

            splitNameParam = "insights_export-api_pbi-connector",
            response = SplitEvaluatorClient.GetTreatmentWithConfig(splitNameParam),

            defaultPageSize = "120000",
            splitResult =
                if response = null then
                    [ ConfigType = "streaming", PageSize = defaultPageSize ]
                else
                    try
                        let
                            // Get the status code from the response metadata
                            statusCode = Value.Metadata(response)[Response.Status],
                            responseText = Text.FromBinary(response),

                            // Parse the JSON response based on the status code
                            resultRecord =
                                if statusCode = 200 then
                                    let
                                        parsedResponse = Json.Document(responseText),
                                        configText = try parsedResponse[config] otherwise null,
                                        configJson = try Json.Document(configText) otherwise [],
                                        configType = try configJson[type] otherwise "streaming",
                                        pageSize = try configJson[pageSize] otherwise defaultPageSize
                                    in
                                        if Value.Is(pageSize, type number) then
                                            [ ConfigType = configType, PageSize = pageSize ]
                                        else
                                            [ ConfigType = configType, PageSize = defaultPageSize ]
                                else
                                    [ ConfigType = "streaming", PageSize = defaultPageSize ]
                        in
                            resultRecord
                    otherwise [ ConfigType = "streaming", PageSize = defaultPageSize ],

            configType = splitResult[ConfigType],
            pageSize = Text.From(splitResult[PageSize]), // in case PageSize is stored as a number in Split

            // Check if operational tables should be shown
            opTableSplitName = "insights_op-table-in-pbi-desktop",
            opTableResponse = SplitEvaluatorClient.GetTreatmentWithConfig(opTableSplitName),
            showOperationalTables =
                if opTableResponse = null then
                    false
                else
                    try
                        let
                            responseText = Text.FromBinary(opTableResponse),
                            parsedResponse = Json.Document(responseText),
                            treatment = try parsedResponse[treatment] otherwise "off"
                        in
                            treatment = "on" // Also compares the treatment value to "on" and returns true if they are equal
                    otherwise false
        in
            Main(normalizedSource, VenaBasic, Utils, pbic_version, apiVersion, configType, pageSize, showOperationalTables, showTextIntersections, modelQuery)
    in
        result;

VenaImpl = (source as text, optional modelQuery as text, optional apiVersion as text) as table =>
    VenaImpl2(source, [
        modelQuery = modelQuery,
        apiVersion = apiVersion
    ]);


CodeDTO.Fetch = () => [
                        Main.pqm = Text.FromBinary(Extension.Contents("Main.pqm")),
                        Utils.pqm = Text.FromBinary(Extension.Contents("Utils.pqm"))
                      ];

// Data Source Kind description
Vena = [
    TestConnection = (dataSourcePath) =>
    let
        json = Json.Document(dataSourcePath),
        source = json[source]
    in
        {"Vena.Contents2", source},

    Authentication = [
        UsernamePassword = [
            UsernameLabel = "apiUser",
            PasswordLabel = "apiKey",
            Label = "Application Token"
        ]
    ],
    Label = Extension.LoadString("DataSourceLabel")
];

// Data Source UI publishing description
Vena.Publish = [
    Category = "Other",
    ButtonText = { Extension.LoadString("ButtonTitle"), Extension.LoadString("ButtonHelp") },
    LearnMoreUrl = "https://www.venasolutions.com/platform/microsoft/insights",
    SourceImage = Vena.Icons,
    SourceTypeImage = Vena.Icons
];

Vena.Icons = [
    Icon16 = { Extension.Contents("Vena16.png"), Extension.Contents("Vena20.png"), Extension.Contents("Vena24.png"), Extension.Contents("Vena32.png") },
    Icon32 = { Extension.Contents("Vena32.png"), Extension.Contents("Vena40.png"), Extension.Contents("Vena48.png"), Extension.Contents("Vena64.png") }
];
