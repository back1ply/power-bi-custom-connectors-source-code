[
    Version = "1.0.2",
    Requires = [
        Legacy = "[0.0,)",
        DataSource = "[0.0,)",
        Environment = "[0.0,)",
        Extensibility = "[0.0,)",
        MicrosoftGraph = "[0.0,)"
    ]
]
section MicrosoftGraphCalendar;

[DataSource.Kind="MicrosoftGraphCalendar", Publish="MicrosoftGraphCalendar.Publish"]
shared MicrosoftGraphCalendar.Contents = Value.ReplaceType(MicrosoftGraphCalendarImpl, MicrosoftGraphCalendarType);

MicrosoftGraphCalendarImpl = (optional options as record) =>
    let
        _options = options ?? [],
        collection = if (_options[HierarchicalNavigation]? = false) then "Events" else "Calendars",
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

MicrosoftGraphCalendarType = type function (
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
            Code = "MicrosoftGraphCalendar.Contents()"
        ]}
    ];

// Data Source Kind description
MicrosoftGraphCalendar = [
    TestConnection = (resource) => { "MicrosoftGraphCalendar.Contents" },
    Authentication = [
        // TODO: Add sov cloud support
        Aad = [
            AuthorizationUri = "https://login.microsoftonline.com/common/oauth2/authorize",
            Resource = "https://graph.microsoft.com/",
            Scope = "Calendars.Read"
        ]
    ],
    Label = Extension.LoadString("ConnectorName")
];

// Data Source UI publishing description
MicrosoftGraphCalendar.Publish = [
    Beta = true,
    Category = "Online Services",
    ButtonText = { Extension.LoadString("ButtonTitle"), Extension.LoadString("ButtonHelp") },
    SourceImage = MicrosoftGraphCalendar.Icons,
    SourceTypeImage = MicrosoftGraphCalendar.Icons
];

MicrosoftGraphCalendar.Icons = [
    Icon16 = {
        Extension.Contents("MicrosoftGraphCalendar16.png"),
        Extension.Contents("MicrosoftGraphCalendar24.png"),
        Extension.Contents("MicrosoftGraphCalendar32.png"),
        Extension.Contents("MicrosoftGraphCalendar40.png")
    },
    Icon32 = {
        Extension.Contents("MicrosoftGraphCalendar40.png"),
        Extension.Contents("MicrosoftGraphCalendar48.png"),
        Extension.Contents("MicrosoftGraphCalendar64.png"),
        Extension.Contents("MicrosoftGraphCalendar80.png")
    }
];

InvokeBaseFunction = (collection as text, optional mailboxAddress as text, optional options as record) =>
    Extension.InvokeWithCredentials(
        (datasource) => Extension.CurrentCredential(),
        () => MicrosoftGraph.Contents(mailboxAddress, options){[Name=collection]}[Data]
    );

MicrosoftGraph.Contents = try #shared[MicrosoftGraph.Contents] otherwise (mailboxAddress as text, optional options as record) => error "MicrosoftGraph module has not been loaded.";
