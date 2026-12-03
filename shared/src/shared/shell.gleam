import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/string
import lustre/attribute
import lustre/element.{type Element}
import lustre/element/html
import lustre/event
import shared/analysis.{type AnalysisResponse}
import shared/cap

pub type Stage {
  Seedling
  Vegetation
  Flowering
}

pub type Status {
  Waiting
  Loading
  Problem(String)
  Ready(AnalysisResponse)
}

pub type Payer {
  GrowerKey
  OperatorTestAccount
}

pub type Model {
  Model(
    stage: Option(Stage),
    readings: String,
    csv_name: String,
    api_key: String,
    payer: Payer,
    status: Status,
    result: Option(AnalysisResponse),
  )
}

pub type Msg {
  StageChosen(Stage)
  ReadingsChanged(String)
  CsvChosen(String)
  CsvCleared
  KeyChanged(String)
  PayerChosen(Payer)
  AnalyzeClicked
  AnalyzeFinished(Result(AnalysisResponse, String))
}

pub fn initial_model() -> Model {
  Model(
    stage: None,
    readings: "",
    csv_name: "",
    api_key: "",
    payer: GrowerKey,
    status: Waiting,
    result: None,
  )
}

pub fn stage_wire(stage: Stage) -> String {
  case stage {
    Seedling -> "seedling"
    Vegetation -> "vegetation"
    Flowering -> "flowering"
  }
}

/// State change for a message. The browser sends the request only when this
/// moves the status to `Loading`.
pub fn apply(model: Model, msg: Msg) -> Model {
  case msg {
    StageChosen(stage) -> Model(..model, stage: Some(stage))
    ReadingsChanged(readings) -> Model(..model, readings:)
    CsvChosen(csv_name) -> Model(..model, csv_name:)
    CsvCleared -> Model(..model, csv_name: "")
    KeyChanged(api_key) -> Model(..model, api_key:)
    PayerChosen(payer) -> Model(..model, payer:)
    AnalyzeClicked ->
      case ready(model) {
        Error(block) -> Model(..model, status: Problem(block_message(block)))
        Ok(_) -> Model(..model, status: Loading)
      }
    AnalyzeFinished(Ok(response)) ->
      Model(..model, status: Ready(response), result: Some(response))
    AnalyzeFinished(Error(message)) -> Model(..model, status: Problem(message))
  }
}

pub fn view(model: Model) -> Element(Msg) {
  html.div([attribute.class("container")], [
    header(),
    html.main([], [form(model), recommendations(model)]),
    footer(),
  ])
}

fn missing_readings() -> String {
  "Paste a few readings."
}

fn waiting_copy() -> Element(Msg) {
  html.p([attribute.class("placeholder")], [
    html.text("Your AI recommendations will appear here..."),
  ])
}

fn readings_group(model: Model) -> Element(Msg) {
  let error = readings_error(model)
  html.div([attribute.class("form-group")], [
    html.label([attribute.for("readings")], [html.text("Readings")]),
    html.textarea(readings_attributes(model, error), ""),
    readings_message(error),
  ])
}

fn readings_error(model: Model) -> Option(String) {
  case model.csv_name == "", model.status {
    True, Problem(message) ->
      case message == missing_readings() {
        True -> Some(message)
        False -> None
      }
    _, _ -> None
  }
}

fn readings_attributes(
  model: Model,
  error: Option(String),
) -> List(attribute.Attribute(Msg)) {
  let base = [
    attribute.id("readings"),
    attribute.placeholder(
      "Paste a few readings, for example: 82 F, 68% RH, VPD 1.4",
    ),
    attribute.rows(8),
    attribute.value(model.readings),
    event.on_input(ReadingsChanged),
  ]
  case readings_described_by(model, error) {
    None -> base
    Some(id) -> [
      attribute.attribute("aria-invalid", "true"),
      attribute.attribute("aria-describedby", id),
      ..base
    ]
  }
}

fn readings_described_by(
  model: Model,
  error: Option(String),
) -> Option(String) {
  case error, paste_server_error(model) {
    Some(_), _ -> Some("readings-error")
    None, Some(_) -> Some("analysis-error")
    None, None -> None
  }
}

fn readings_message(error: Option(String)) -> Element(Msg) {
  case error {
    None -> html.text("")
    Some(message) -> announced("readings-error", "field-error", message)
  }
}

type Block {
  NeedStage
  NeedReadings
  NeedKey
}

fn ready(model: Model) -> Result(Nil, Block) {
  case model.stage {
    None -> Error(NeedStage)
    Some(_) ->
      case string.trim(model.readings) == "" && model.csv_name == "" {
        True -> Error(NeedReadings)
        False -> key_ready(model)
      }
  }
}

fn key_ready(model: Model) -> Result(Nil, Block) {
  case model.payer, string.trim(model.api_key) == "" {
    OperatorTestAccount, _ -> Ok(Nil)
    GrowerKey, True -> Error(NeedKey)
    GrowerKey, False -> Ok(Nil)
  }
}

fn block_message(block: Block) -> String {
  case block {
    NeedStage -> "Choose a growth stage."
    NeedReadings -> missing_readings()
    NeedKey -> "Paste an API key."
  }
}

fn payer_fieldset(model: Model) -> Element(Msg) {
  html.fieldset([attribute.class("payer")], [
    html.legend([], [html.text("Who pays")]),
    payer_choice(model, GrowerKey, "payer-grower", "My API key"),
    payer_choice(
      model,
      OperatorTestAccount,
      "payer-operator",
      "Operator test account",
    ),
    payer_note(model),
  ])
}

fn payer_choice(
  model: Model,
  payer: Payer,
  id: String,
  label: String,
) -> Element(Msg) {
  html.label([attribute.class("payer-choice"), attribute.for(id)], [
    html.input([
      attribute.id(id),
      attribute.type_("radio"),
      attribute.name("payer"),
      attribute.value(payer_value(payer)),
      attribute.checked(model.payer == payer),
      event.on_click(PayerChosen(payer)),
    ]),
    html.span([], [html.text(label)]),
  ])
}

fn payer_value(payer: Payer) -> String {
  case payer {
    GrowerKey -> ""
    OperatorTestAccount -> cap.over_cap_id
  }
}

fn payer_note(model: Model) -> Element(Msg) {
  case model.payer {
    GrowerKey -> html.text("")
    OperatorTestAccount ->
      html.small([attribute.id("payer-note")], [html.text(cap.cap_reached)])
  }
}

fn key_hint(model: Model) -> String {
  case model.payer {
    GrowerKey ->
      "The key stays in this browser and is sent only when you analyze."
    OperatorTestAccount ->
      "The Operator test account control shows the refusal for a fixture that is always over its usage cap."
  }
}

fn header() -> Element(Msg) {
  html.header([], [
    html.h1([], [html.text("🌱 Grow Assist")]),
    html.p([], [html.text("AI-powered grow tent optimization")]),
  ])
}

fn form(model: Model) -> Element(Msg) {
  html.section([attribute.class("input-section")], [
    html.h2([], [html.text("Growth stage")]),
    html.p([], [
      html.text(
        "Seedling, vegetation, and flowering targets used for recommendations.",
      ),
    ]),
    html.div([attribute.class("growth-stage-selector")], [
      stage_card(
        model,
        Seedling,
        "🌱",
        "Seedling",
        "VPD 0.4-0.8 kPa",
        "68-77°F",
        "70-80% RH",
      ),
      stage_card(
        model,
        Vegetation,
        "🌿",
        "Vegetation",
        "VPD 0.8-1.2 kPa",
        "72-82°F",
        "55-70% RH",
      ),
      stage_card(
        model,
        Flowering,
        "🌸",
        "Flowering",
        "VPD 1.2-1.6 kPa",
        "68-79°F",
        "40-50% RH",
      ),
    ]),
    csv_upload(model),
    readings_group(model),
    payer_fieldset(model),
    html.div([attribute.class("form-group")], [
      html.label([attribute.for("api-key")], [html.text("API key")]),
      html.input([
        attribute.id("api-key"),
        attribute.type_("password"),
        attribute.autocomplete("off"),
        attribute.placeholder("Ollama API key"),
        attribute.value(model.api_key),
        attribute.attribute("spellcheck", "false"),
        event.on_input(KeyChanged),
      ]),
      html.small([], [html.text(key_hint(model))]),
    ]),
    html.button(
      [
        attribute.class("btn-primary"),
        attribute.type_("button"),
        attribute.disabled(model.status == Loading),
        event.on_click(AnalyzeClicked),
      ],
      [
        html.text(case model.status {
          Loading -> "Analyzing…"
          _ -> "Analyze"
        }),
      ],
    ),
  ])
}

fn csv_upload(model: Model) -> Element(Msg) {
  let error = file_error(model)
  html.div([], [
    html.div([attribute.class("file-upload-wrapper")], [
      html.input(file_attributes(error)),
      html.label(
        [
          attribute.for("readings-file"),
          attribute.class("file-upload-label"),
        ],
        [
          html.div([attribute.class("file-upload-icon")], [html.text("📄")]),
          html.div([attribute.class("file-upload-text")], [
            html.span([attribute.class("file-upload-title")], [
              html.text("Upload a CSV"),
            ]),
            html.span([attribute.class("file-upload-hint")], [
              html.text(
                "Temperature, humidity, light or PPFD, and soil moisture. Extra columns are kept.",
              ),
            ]),
          ]),
        ],
      ),
    ]),
    file_message(error),
    chosen_file(model),
  ])
}

fn file_attributes(error: Option(String)) -> List(attribute.Attribute(Msg)) {
  let base = [
    attribute.id("readings-file"),
    attribute.class("file-input"),
    attribute.type_("file"),
    attribute.name("csv"),
    attribute.accept([".csv", "text/csv"]),
    event.on_change(CsvChosen),
  ]
  case error {
    None -> base
    Some(_) -> [
      attribute.attribute("aria-invalid", "true"),
      attribute.attribute("aria-describedby", "file-error"),
      ..base
    ]
  }
}

fn file_message(error: Option(String)) -> Element(Msg) {
  case error {
    None -> html.text("")
    Some(message) -> announced("file-error", "field-error", message)
  }
}

fn file_error(model: Model) -> Option(String) {
  case model.csv_name != "", model.status {
    True, Problem(message) ->
      case csv_rejection(message) {
        True -> Some(message)
        False -> None
      }
    _, _ -> None
  }
}

fn csv_rejection(message: String) -> Bool {
  case message {
    "Paste a few readings."
    | "That file is not a readable CSV."
    | "That CSV needs a temperature, humidity, light, or soil moisture column."
    | "That CSV is too large."
    | "Choose a CSV file."
    | "Write each reading as a number like 82 or 25.5, with one optional unit (°C, °F, %, or kPa)." ->
      True
    _ -> False
  }
}

fn paste_server_error(model: Model) -> Option(String) {
  case model.csv_name == "", model.status {
    True, Problem(message) ->
      case message == missing_readings() {
        True -> None
        False -> control_message(message)
      }
    _, _ -> None
  }
}

fn control_message(message: String) -> Option(String) {
  case message {
    "Choose a growth stage." | "Paste an API key." -> None
    _ -> Some(message)
  }
}

fn announced(id: String, class: String, message: String) -> Element(Msg) {
  html.p(
    [
      attribute.id(id),
      attribute.class(class),
      attribute.attribute("aria-live", "polite"),
    ],
    [html.text(message)],
  )
}

fn chosen_file(model: Model) -> Element(Msg) {
  case model.csv_name == "" {
    True -> html.text("")
    False ->
      html.div([attribute.class("file-name-display has-file")], [
        html.span([], [html.text(model.csv_name)]),
        html.button(
          [
            attribute.class("file-clear"),
            attribute.type_("button"),
            event.on_click(CsvCleared),
          ],
          [html.text("Remove")],
        ),
      ])
  }
}

fn stage_card(
  model: Model,
  stage: Stage,
  icon: String,
  name: String,
  vpd: String,
  temperature: String,
  humidity: String,
) -> Element(Msg) {
  html.button(
    [
      attribute.class("stage-card"),
      attribute.type_("button"),
      attribute.attribute("aria-label", name),
      attribute.data("selected", selected(model.stage, stage)),
      event.on_click(StageChosen(stage)),
    ],
    [
      html.div(
        [
          attribute.class("stage-icon"),
          attribute.attribute("aria-hidden", "true"),
        ],
        [html.text(icon)],
      ),
      html.div([attribute.class("stage-name")], [html.text(name)]),
      html.div([attribute.class("stage-vpd")], [html.text(vpd)]),
      html.div([attribute.class("stage-details")], [
        html.span([], [html.text(temperature)]),
        html.span([], [html.text(humidity)]),
      ]),
    ],
  )
}

fn selected(current: Option(Stage), stage: Stage) -> String {
  case current {
    Some(chosen) if chosen == stage -> "true"
    _ -> "false"
  }
}

fn recommendations(model: Model) -> Element(Msg) {
  html.section([attribute.class("response-section")], [
    html.h2(
      [attribute.id("results-heading"), attribute.attribute("tabindex", "-1")],
      [html.text("AI Recommendations")],
    ),
    html.div([attribute.class("response-container")], [response_body(model)]),
  ])
}

fn response_body(model: Model) -> Element(Msg) {
  case model.status {
    Waiting -> waiting_copy()
    Loading ->
      html.p([attribute.class("analysis-loading")], [
        html.text("Analyzing your tent…"),
      ])
    Problem(message) ->
      case readings_error(model), file_error(model) {
        Some(_), _ -> waiting_copy()
        _, Some(_) -> waiting_copy()
        None, None -> analysis_problem(model, message)
      }
    Ready(response) -> recommendation_result(response)
  }
}

fn analysis_problem(model: Model, message: String) -> Element(Msg) {
  let error = announced("analysis-error", "analysis-error", message)
  case model.result {
    None -> error
    Some(response) -> html.div([], [error, recommendation_result(response)])
  }
}

fn recommendation_result(response: AnalysisResponse) -> Element(Msg) {
  html.div([], [
    html.div([attribute.class("analysis-summary")], [
      html.h3([], [html.text("Summary")]),
      html.p([], [html.text(analysis.summary(response))]),
    ]),
    html.div(
      [attribute.class("recommendations-list")],
      list_cards(analysis.recommendations(response)),
    ),
  ])
}

fn list_cards(
  recommendations: List(analysis.Recommendation),
) -> List(Element(Msg)) {
  list.map(recommendations, card)
}

fn card(recommendation: analysis.Recommendation) -> Element(Msg) {
  let priority = analysis.priority(recommendation)
  let class = "recommendation-card " <> priority_class(priority)
  html.article([attribute.class(class)], [
    html.div([attribute.class("recommendation-header")], [
      html.h4([], [html.text(analysis.title(recommendation))]),
      html.span(
        [attribute.class("priority-badge " <> priority_class(priority))],
        [html.text(priority_label(priority))],
      ),
    ]),
    html.p([attribute.class("recommendation-description")], [
      html.text(analysis.description(recommendation)),
    ]),
    product_block(analysis.product(recommendation)),
  ])
}

fn product_block(product: Option(analysis.ProductLink)) -> Element(Msg) {
  case product {
    None -> html.text("")
    Some(product) ->
      html.div([attribute.class("product-recommendation")], [
        html.div([attribute.class("product-info")], [
          html.div([attribute.class("product-icon")], [html.text("🛒")]),
          html.div([attribute.class("product-details")], [
            html.strong([], [html.text(analysis.name(product))]),
            price_line(analysis.price_range(product)),
          ]),
        ]),
        html.a(
          [
            attribute.class("product-link"),
            attribute.href(analysis.url(product)),
            attribute.target("_blank"),
            attribute.rel("noopener noreferrer"),
          ],
          [html.text("View product")],
        ),
      ])
  }
}

fn price_line(price: Option(String)) -> Element(Msg) {
  case price {
    None -> html.text("")
    Some(price) ->
      html.span([attribute.class("product-price")], [html.text(price)])
  }
}

fn priority_class(priority: analysis.Priority) -> String {
  case priority {
    analysis.High -> "priority-high"
    analysis.Medium -> "priority-medium"
    analysis.Low -> "priority-low"
  }
}

fn priority_label(priority: analysis.Priority) -> String {
  case priority {
    analysis.High -> "High Impact"
    analysis.Medium -> "Medium Impact"
    analysis.Low -> "Low Impact"
  }
}

fn footer() -> Element(Msg) {
  html.footer([], [
    html.p([], [
      html.text("Optimized for seedling, vegetation, and flowering stages"),
    ]),
  ])
}
