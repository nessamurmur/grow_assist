import gleam/option.{None, Some}
import gleam/string
import gleeunit
import lustre/element
import shared/analysis
import shared/cap
import shared/prompt
import shared/shell

pub fn main() {
  gleeunit.main()
}

pub fn fill_inserts_catalog_test() {
  let assert Ok(prompt) =
    prompt.fill("Advice:\n{product_links}\nThanks.", "CLOUDLAB 844")
  assert string.contains(does: prompt, contain: "CLOUDLAB 844")
  assert !string.contains(does: prompt, contain: "{product_links}")
}

pub fn fill_requires_placeholder_test() {
  assert prompt.fill("no marker", "catalog") == Error(prompt.MissingPlaceholder)
}

pub fn shell_renders_grow_assist_test() {
  let html = shell.view(shell.initial_model()) |> element.to_string
  assert string.contains(does: html, contain: "Grow Assist")
  assert string.contains(
    does: html,
    contain: "Your AI recommendations will appear here...",
  )
  assert string.contains(does: html, contain: "0.4-0.8 kPa")
  assert string.contains(does: html, contain: "0.8-1.2 kPa")
  assert string.contains(does: html, contain: "1.2-1.6 kPa")
  assert string.contains(does: html, contain: "Analyze")
  assert string.contains(does: html, contain: "API key")
  assert string.contains(does: html, contain: "Readings")
  assert string.contains(does: html, contain: "Upload a CSV")
  assert string.contains(does: html, contain: "readings-file")
}

pub fn shell_shows_a_recommendation_and_product_link_test() {
  let assert Ok(product) =
    analysis.product_link(
      "HYDRONE 5 Dehumidifier",
      "https://acinfinity.com/hydroponics-growers/hydrone-5",
      Some("$399-499"),
    )
  let assert Ok(first) =
    analysis.recommendation(
      "Lower the humidity",
      "Run a dehumidifier.",
      analysis.High,
      Some(product),
    )
  let assert Ok(second) =
    analysis.recommendation(
      "Increase airflow",
      "Point a clip fan across the canopy.",
      analysis.Medium,
      None,
    )
  let assert Ok(response) =
    analysis.analysis_response("The tent is too humid.", [first, second])
  let model =
    shell.apply(shell.initial_model(), shell.AnalyzeFinished(Ok(response)))
  let html = shell.view(model) |> element.to_string
  assert string.contains(does: html, contain: "The tent is too humid.")
  assert string.contains(does: html, contain: "Lower the humidity")
  assert string.contains(does: html, contain: "High Impact")
  assert string.contains(
    does: html,
    contain: "https://acinfinity.com/hydroponics-growers/hydrone-5",
  )
  assert string.contains(does: html, contain: "View product")
}

pub fn empty_readings_error_sits_beside_the_field_test() {
  let model = shell.Model(..shell.initial_model(), stage: Some(shell.Seedling))
  let model = shell.apply(model, shell.AnalyzeClicked)
  let html = shell.view(model) |> element.to_string
  assert string.contains(does: html, contain: "id=\"readings-error\"")
  assert string.contains(does: html, contain: "Paste a few readings.")
  assert string.contains(
    does: html,
    contain: "aria-describedby=\"readings-error\"",
  )
  assert string.contains(does: html, contain: "aria-invalid=\"true\"")
  assert !string.contains(does: html, contain: "analysis-error")
}

pub fn server_problem_stays_beside_analyze_and_keeps_readings_test() {
  let model =
    shell.Model(
      stage: Some(shell.Seedling),
      readings: "82 F, 68% RH",
      csv_name: "",
      api_key: "secret",
      payer: shell.GrowerKey,
      status: shell.Problem("The analysis request failed."),
      result: None,
    )
  let html = shell.view(model) |> element.to_string
  assert string.contains(does: html, contain: "class=\"analysis-error\"")
  assert string.contains(does: html, contain: "The analysis request failed.")
  assert string.contains(does: html, contain: "82 F, 68% RH")
  assert !string.contains(does: html, contain: "readings-error")
}

pub fn paste_error_is_announced_on_the_readings_control_test() {
  let model =
    shell.Model(
      stage: Some(shell.Seedling),
      readings: "82 F, 68% RH",
      csv_name: "",
      api_key: "secret",
      payer: shell.GrowerKey,
      status: shell.Problem("The analysis request failed."),
      result: None,
    )
  let html = shell.view(model) |> element.to_string
  assert string.contains(does: html, contain: "id=\"analysis-error\"")
  assert string.contains(does: html, contain: "aria-live=\"polite\"")
  assert string.contains(
    does: html,
    contain: "aria-describedby=\"analysis-error\"",
  )
  assert string.contains(does: html, contain: "aria-invalid=\"true\"")
  assert !string.contains(does: html, contain: "readings-error")
  assert !string.contains(does: html, contain: "file-error")
}

pub fn file_error_is_announced_on_the_file_control_test() {
  let model =
    shell.Model(
      stage: Some(shell.Flowering),
      readings: "",
      csv_name: "notes.csv",
      api_key: "secret",
      payer: shell.GrowerKey,
      status: shell.Problem("Paste a few readings."),
      result: None,
    )
  let html = shell.view(model) |> element.to_string
  assert string.contains(does: html, contain: "id=\"file-error\"")
  assert string.contains(does: html, contain: "aria-live=\"polite\"")
  assert string.contains(does: html, contain: "aria-describedby=\"file-error\"")
  assert string.contains(does: html, contain: "aria-invalid=\"true\"")
  assert string.contains(does: html, contain: "Paste a few readings.")
  assert !string.contains(does: html, contain: "readings-error")
  assert !string.contains(does: html, contain: "analysis-error")
}

pub fn bad_field_is_announced_on_the_file_control_test() {
  let message =
    "Write each reading as a number like 82 or 25.5, with one optional unit (°C, °F, %, or kPa)."
  let model =
    shell.Model(
      stage: Some(shell.Flowering),
      readings: "",
      csv_name: "tent-readings.csv",
      api_key: "secret",
      payer: shell.GrowerKey,
      status: shell.Problem(message),
      result: None,
    )
  let html = shell.view(model) |> element.to_string
  assert string.contains(does: html, contain: "id=\"file-error\"")
  assert string.contains(does: html, contain: message)
  assert !string.contains(does: html, contain: "analysis-error")
}

pub fn csv_analysis_failure_stays_beside_analyze_test() {
  let assert Ok(product) =
    analysis.product_link(
      "HYDRONE 5 Dehumidifier",
      "https://acinfinity.com/hydroponics-growers/hydrone-5",
      None,
    )
  let assert Ok(first) =
    analysis.recommendation(
      "Lower the humidity",
      "Run a dehumidifier.",
      analysis.High,
      Some(product),
    )
  let assert Ok(second) =
    analysis.recommendation(
      "Increase airflow",
      "Point a clip fan across the canopy.",
      analysis.Medium,
      None,
    )
  let assert Ok(response) =
    analysis.analysis_response("The tent is too humid.", [first, second])
  let model =
    shell.Model(
      stage: Some(shell.Flowering),
      readings: "",
      csv_name: "tent-readings.csv",
      api_key: "secret",
      payer: shell.GrowerKey,
      status: shell.Problem("The analysis request failed."),
      result: Some(response),
    )
  let html = shell.view(model) |> element.to_string
  assert string.contains(does: html, contain: "id=\"analysis-error\"")
  assert string.contains(does: html, contain: "aria-live=\"polite\"")
  assert string.contains(does: html, contain: "The analysis request failed.")
  assert string.contains(does: html, contain: "tent-readings.csv")
  assert string.contains(does: html, contain: "The tent is too humid.")
  assert !string.contains(does: html, contain: "file-error")
  assert !string.contains(
    does: html,
    contain: "Your AI recommendations will appear here...",
  )
}

pub fn empty_paste_error_is_a_live_region_test() {
  let model = shell.Model(..shell.initial_model(), stage: Some(shell.Seedling))
  let model = shell.apply(model, shell.AnalyzeClicked)
  let html = shell.view(model) |> element.to_string
  assert string.contains(does: html, contain: "id=\"readings-error\"")
  assert string.contains(does: html, contain: "aria-live=\"polite\"")
  assert string.contains(
    does: html,
    contain: "aria-describedby=\"readings-error\"",
  )
}

pub fn stage_emoji_is_hidden_from_the_name_test() {
  let html = shell.view(shell.initial_model()) |> element.to_string
  assert string.contains(does: html, contain: "aria-hidden=\"true\"")
  assert string.contains(does: html, contain: "aria-label=\"Seedling\"")
  assert string.contains(does: html, contain: "aria-label=\"Vegetation\"")
  assert string.contains(does: html, contain: "aria-label=\"Flowering\"")
}

pub fn results_heading_is_in_the_document_test() {
  let html = shell.view(shell.initial_model()) |> element.to_string
  assert string.contains(does: html, contain: "id=\"results-heading\"")
  assert string.contains(does: html, contain: "tabindex=\"-1\"")
}

pub fn analyze_requires_a_stage_readings_and_key_test() {
  let model = shell.apply(shell.initial_model(), shell.AnalyzeClicked)
  let assert shell.Problem(message) = model.status
  assert string.contains(does: message, contain: "growth stage")

  let model =
    shell.Model(
      ..shell.initial_model(),
      stage: Some(shell.Flowering),
      readings: "82 F",
      api_key: "secret",
    )
  let model = shell.apply(model, shell.AnalyzeClicked)
  assert model.status == shell.Loading
  assert model.api_key == "secret"
}

pub fn analyze_accepts_a_csv_without_pasted_readings_test() {
  let model =
    shell.Model(
      ..shell.initial_model(),
      stage: Some(shell.Flowering),
      api_key: "secret",
    )
  let blocked = shell.apply(model, shell.AnalyzeClicked)
  let assert shell.Problem(message) = blocked.status
  assert string.contains(does: message, contain: "Paste a few readings.")

  let model = shell.apply(model, shell.CsvChosen("tent-readings.csv"))
  let html = shell.view(model) |> element.to_string
  assert string.contains(does: html, contain: "tent-readings.csv")
  let model = shell.apply(model, shell.AnalyzeClicked)
  assert model.status == shell.Loading
}

pub fn who_pays_offers_the_operator_test_account_test() {
  let html = shell.view(shell.initial_model()) |> element.to_string
  assert string.contains(does: html, contain: "Who pays")
  assert string.contains(does: html, contain: "My API key")
  assert string.contains(does: html, contain: "Operator test account")
  assert string.contains(does: html, contain: "id=\"payer-operator\"")
}

pub fn operator_test_account_analyzes_without_an_api_key_test() {
  let model =
    shell.Model(
      ..shell.initial_model(),
      stage: Some(shell.Flowering),
      readings: "82 F",
      payer: shell.OperatorTestAccount,
    )
  let html = shell.view(model) |> element.to_string
  assert string.contains(
    does: html,
    contain: "The Operator test account control shows the refusal for a fixture that is always over its usage cap.",
  )
  let model = shell.apply(model, shell.AnalyzeClicked)
  assert model.status == shell.Loading
  assert model.api_key == ""
}

pub fn cap_refusal_is_shown_beside_analyze_test() {
  let model =
    shell.Model(
      ..shell.initial_model(),
      stage: Some(shell.Flowering),
      readings: "82 F",
      payer: shell.OperatorTestAccount,
      status: shell.Problem(cap.cap_reached),
    )
  let html = shell.view(model) |> element.to_string
  assert string.contains(does: html, contain: "id=\"analysis-error\"")
  assert string.contains(does: html, contain: "reached its usage cap")
  assert string.contains(does: html, contain: "analysis was refused")
}
