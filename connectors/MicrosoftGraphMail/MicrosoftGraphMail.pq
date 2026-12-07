[
    Version = "1.0.12",
    Requires = [
        Legacy = "[0.0,)",
        DataSource = "[0.0,)",
        Environment = "[0.0,)",
        Extensibility = "[0.0,)",
        MicrosoftGraph = "[0.0,)"
    ]
]
section MicrosoftGraphMail;

[DataSource.Kind="MicrosoftGraphMail", Publish="MicrosoftGraphMail.Publish"]
shared MicrosoftGraphMail.Contents = Value.ReplaceType(MicrosoftGraphMailImpl, MicrosoftGraphMailType);

MicrosoftGraphMailImpl = (optional options as record) =>
    let
        _options = options ?? [],
        collection = if (_options[HierarchicalNavigation]? = false) then "Messages" else "MailFolders",
        columnView = _options[ColumnView]?,
        showAllColumns =
            if (columnView = null) then
                null
            else if (columnView = "Basic") then
                false
            else if (columnView = "All") then
                true
            else
                error Error.Record(
                    "Expression.Error",
                    Extension.LoadString("ColumnViewInvalid"),
                    null
                ),
        // Remove user-facing options that we handle at wrapper level
        baseOptions = Record.RemoveFields(
            _options,
            {"HierarchicalNavigation", "ColumnView", "ShowAllColumns"},
            MissingField.Ignore
        ),
        // Inject connector-controlled options: DefaultPageSize (page size when no user limit)
        // and MaxPageSize (cap applied to user limits like Table.FirstN), plus the
        // engine-level ShowAllColumns value mapped from ColumnView.
        // These are internal options between wrapper and base module, not exposed to end users.
        pagedOptions = Record.AddField(Record.AddField(baseOptions, "DefaultPageSize", 100), "MaxPageSize", 100),
        internalOptions =
            if (showAllColumns = null) then
                pagedOptions
            else
                Record.AddField(pagedOptions, "ShowAllColumns", showAllColumns)
    in
        InvokeBaseFunction(collection, null, internalOptions);

MicrosoftGraphMailType = type function (
    optional options as (type [
        optional HierarchicalNavigation = (type logical meta [
            Documentation.FieldCaption = Extension.LoadString("HierarchicalNavigationCaption"),
            Documentation.FieldDescription = Extension.LoadString("HierarchicalNavigationDescription"),
            Documentation.AllowedValues = { true, false }
        ]),
        optional ColumnView = (type text meta [
            Documentation.FieldCaption = Extension.LoadString("ColumnViewCaption"),
            Documentation.FieldDescription = Extension.LoadString("ColumnViewDescription"),
            Documentation.AllowedValues = { "Basic", "All", null }
        ])
    ])
    ) as table meta [
        Documentation.Name = Extension.LoadString("FunctionName"),
        Documentation.Caption = Extension.LoadString("FunctionName"),
        Documentation.Description = Extension.LoadString("FunctionDescription"),
        Documentation.LongDescription = Extension.LoadString("FunctionLongDescription"),
        Documentation.Examples = {[
            Description = Extension.LoadString("ExampleDescription"),
            Code = "MicrosoftGraphMail.Contents()"
        ]}
    ];

// Data Source Kind description
MicrosoftGraphMail = [
    TestConnection = (resource) => { "MicrosoftGraphMail.Contents" },
    Authentication = [
        // TODO: Add sov cloud support
        Aad = [
            AuthorizationUri = "https://login.microsoftonline.com/common/oauth2/authorize",
            Resource = "https://graph.microsoft.com/",
            Scope = "Mail.Read"
        ]
    ],
    Label = Extension.LoadString("ConnectorName")
];

// Data Source UI publishing description
MicrosoftGraphMail.Publish = [
    Beta = true,
    Category = "Online Services",
    ButtonText = { Extension.LoadString("ButtonTitle"), Extension.LoadString("ButtonHelp") },
    SourceImage = MicrosoftGraphMail.Icons,
    SourceTypeImage = MicrosoftGraphMail.Icons
];

MicrosoftGraphMail.Icons = [
    Icon16 = {
        Extension.Contents("MicrosoftGraphMail16.png"),
        Extension.Contents("MicrosoftGraphMail24.png"),
        Extension.Contents("MicrosoftGraphMail32.png"),
        Extension.Contents("MicrosoftGraphMail40.png")
    },
    Icon32 = {
        Extension.Contents("MicrosoftGraphMail40.png"),
        Extension.Contents("MicrosoftGraphMail48.png"),
        Extension.Contents("MicrosoftGraphMail64.png"),
        Extension.Contents("MicrosoftGraphMail80.png")
    }
];

InvokeBaseFunction = (collection as text, optional mailboxAddress as text, optional options as record) =>
    Extension.InvokeWithCredentials(
        (datasource) => Extension.CurrentCredential(),
        () => MicrosoftGraph.Contents(mailboxAddress, options){[Name=collection]}[Data]
    );

MicrosoftGraph.Contents = try #shared[MicrosoftGraph.Contents] otherwise (mailboxAddress as text, optional options as record) => error "MicrosoftGraph module has not been loaded.";
