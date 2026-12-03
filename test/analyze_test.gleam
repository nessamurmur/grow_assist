import envoy
import gleam/bit_array
import gleam/http
import gleam/json
import gleam/string
import gleeunit
import wisp
import wisp/simulate

import grow_assist/req_llm
import grow_assist/router
import shared/analysis_json
import shared/cap

const canary = "grow-assist-canary-7c1e9b2a"

const fixture =
  "{
  \"summary\": \"The tent is too humid for flowering.\",
  \"recommendations\": [
    {
      \"title\": \"Lower the humidity\",
      \"description\": \"Run a dehumidifier so flowering stays near 40-50% RH.\",
      \"priority\": \"high\",
      \"product\": {
        \"name\": \"HYDRONE 5 Dehumidifier\",
        \"url\": \"https://acinfinity.com/hydroponics-growers/hydrone-5\",
        \"price_range\": \"$399-499\"
      }
    },
    {
      \"title\": \"Increase airflow\",
      \"description\": \"Point a clip fan across the canopy.\",
      \"priority\": \"medium\"
    }
  ]
}"

pub fn main() {
  wisp.configure_logger()
  gleeunit.main()
}

pub fn post_analyze_returns_a_recommendation_test() {
  let response =
    router.handle(
      post_analyze("test-key", "82 F, 68% RH"),
      fn(system, user, api_key) {
        assert string.contains(system, "beginner-friendly")
        assert string.contains(user, "Flowering")
        assert string.contains(user, "82 F, 68% RH")
        assert api_key == "test-key"
        analysis_json.decode(fixture)
      },
    )
  assert response.status == 200
  let assert wisp.Text(body) = response.body
  assert string.contains(body, "The tent is too humid for flowering.")
  assert string.contains(
    body,
    "https://acinfinity.com/hydroponics-growers/hydrone-5",
  )
  assert !string.contains(body, "test-key")
}

pub fn post_analyze_rejects_a_blank_key_test() {
  let response =
    router.handle(post_analyze("  ", "82 F"), fn(_system, _user, _api_key) {
      panic as "the key was blank"
    })
  assert response.status == 400
  let assert wisp.Text(body) = response.body
  assert string.contains(body, "API key")
}

const tent_csv =
  "time,temperature,humidity,ppfd,soil_moisture,vpd
2026-11-26T00:00:00Z,82,68,450,42,1.4
2026-11-26T00:05:00Z,83,70,440,41,1.5
"

pub fn post_csv_returns_a_recommendation_test() {
  let response =
    router.handle(post_csv("test-key", tent_csv), fn(system, user, api_key) {
      assert string.contains(system, "beginner-friendly")
      assert string.contains(user, "Flowering")
      assert string.contains(user, "temperature_f")
      assert string.contains(user, "82")
      assert string.contains(user, "1.4")
      assert api_key == "test-key"
      analysis_json.decode(fixture)
    })
  assert response.status == 200
  let assert wisp.Text(body) = response.body
  assert string.contains(body, "The tent is too humid for flowering.")
  assert string.contains(
    body,
    "https://acinfinity.com/hydroponics-growers/hydrone-5",
  )
  assert !string.contains(body, "test-key")
}

pub fn csv_without_a_number_is_the_empty_paste_error_test() {
  let response =
    router.handle(
      post_csv("test-key", "light\nn/a\n"),
      fn(_system, _user, _api_key) {
        panic as "a file with no readings was analyzed"
      },
    )
  assert response.status == 400
  let assert wisp.Text(body) = response.body
  assert string.contains(body, "Paste a few readings.")
}

pub fn csv_with_a_bad_field_names_the_format_test() {
  let response =
    router.handle(
      post_csv("test-key", "temperature\n\"25,5 °C\"\n"),
      fn(_system, _user, _api_key) { panic as "a bad field was analyzed" },
    )
  assert response.status == 400
  let assert wisp.Text(body) = response.body
  assert string.contains(body, "25.5")
  assert string.contains(body, "°C")
  assert string.contains(body, "°F")
  assert string.contains(body, "kPa")
}

pub fn soil_kpa_is_analyzed_test() {
  let response =
    router.handle(
      post_csv("test-key", "soil moisture\n12 kPa\n"),
      fn(_system, user, _api_key) {
        assert string.contains(user, "12 kPa")
        assert string.contains(user, "soil_moisture")
        analysis_json.decode(fixture)
      },
    )
  assert response.status == 200
}

pub fn csv_garbage_is_a_visible_error_test() {
  let response =
    router.handle(
      post_csv("test-key", "hello\nthis is not a csv\n"),
      fn(_system, _user, _api_key) { panic as "garbage was analyzed" },
    )
  assert response.status == 400
  let assert wisp.Text(body) = response.body
  assert string.contains(body, "temperature, humidity, light, or soil moisture")
  let home = router.handle_request(simulate.request(http.Get, "/"))
  assert home.status == 200
}

pub fn csv_upload_without_a_file_is_a_visible_error_test() {
  let response =
    router.handle(
      simulate.request(http.Post, "/analyze")
        |> simulate.multipart_body(
          [#("stage", "flowering"), #("api_key", "test-key")],
          [],
        ),
      fn(_system, _user, _api_key) { panic as "a missing file was analyzed" },
    )
  assert response.status == 400
  let assert wisp.Text(body) = response.body
  assert string.contains(body, "Choose a CSV file.")
}

pub fn canary_key_is_absent_from_logs_and_the_response_test() {
  let #(response, logs) =
    req_llm.capture_logs(fn() {
      router.handle(
        post_analyze(canary, "82 F, 68% RH"),
        fn(_system, _user, api_key) {
          Error("provider failed with " <> api_key)
        },
      )
    })
  assert response.status == 502
  let assert wisp.Text(body) = response.body
  assert !string.contains(body, canary)
  assert string.contains(body, "[redacted]")
  assert !string.contains(logs, canary)
}

pub fn canary_key_is_absent_from_the_csv_response_and_logs_test() {
  let #(response, logs) =
    req_llm.capture_logs(fn() {
      router.handle(post_csv(canary, tent_csv), fn(_system, _user, api_key) {
        Error("provider failed with " <> api_key)
      })
    })
  assert response.status == 502
  let assert wisp.Text(body) = response.body
  assert !string.contains(body, canary)
  assert string.contains(body, "[redacted]")
  assert !string.contains(logs, canary)
}

pub fn over_cap_test_account_does_not_call_the_model_test() {
  let response =
    router.handle(
      post_account(cap.over_cap_id, canary, "82 F, 68% RH"),
      fn(_system, _user, _api_key) { panic as "recommend was called" },
    )
  assert response.status == 429
  let assert wisp.Text(body) = response.body
  assert string.contains(body, "reached its usage cap")
  assert string.contains(body, "analysis was refused")
  assert !string.contains(body, "summary")
  assert !string.contains(body, canary)
}

pub fn over_cap_csv_does_not_call_the_model_test() {
  let response =
    router.handle(
      post_csv_account(cap.over_cap_id, canary, tent_csv),
      fn(_system, _user, _api_key) { panic as "recommend was called" },
    )
  assert response.status == 429
  let assert wisp.Text(body) = response.body
  assert string.contains(body, "reached its usage cap")
  assert !string.contains(body, canary)
}

pub fn under_cap_operator_account_calls_recommend_with_the_operator_key_test() {
  let response =
    with_operator_key(Ok("operator-pays"), fn() {
      router.handle(
        post_account("under-cap", canary, "82 F, 68% RH"),
        fn(_system, _user, api_key) {
          assert api_key == "operator-pays"
          analysis_json.decode(fixture)
        },
      )
    })
  assert response.status == 200
  let assert wisp.Text(body) = response.body
  assert string.contains(body, "The tent is too humid for flowering.")
  assert !string.contains(body, canary)
  assert !string.contains(body, "operator-pays")
}

pub fn under_cap_operator_account_without_a_key_does_not_call_the_model_test() {
  let response =
    with_operator_key(Error(Nil), fn() {
      router.handle(
        post_account("under-cap", canary, "82 F"),
        fn(_system, _user, _api_key) { panic as "recommend was called" },
      )
    })
  assert response.status == 400
  let assert wisp.Text(body) = response.body
  assert string.contains(body, "operator key")
  assert !string.contains(body, canary)
}

fn with_operator_key(key: Result(String, Nil), run: fn() -> a) -> a {
  let previous = envoy.get("GROW_ASSIST_OPERATOR_KEY")
  case key {
    Ok(value) -> envoy.set("GROW_ASSIST_OPERATOR_KEY", value)
    Error(Nil) -> {
      let _ = envoy.unset("GROW_ASSIST_OPERATOR_KEY")
      Nil
    }
  }
  let result = run()
  case previous {
    Ok(value) -> envoy.set("GROW_ASSIST_OPERATOR_KEY", value)
    Error(Nil) -> {
      let _ = envoy.unset("GROW_ASSIST_OPERATOR_KEY")
      Nil
    }
  }
  result
}

fn post_account(
  account: String,
  api_key: String,
  readings: String,
) -> wisp.Request {
  simulate.request(http.Post, "/analyze")
  |> simulate.json_body(
    json.object([
      #("stage", json.string("flowering")),
      #("readings", json.string(readings)),
      #("api_key", json.string(api_key)),
      #("account", json.string(account)),
    ]),
  )
}

fn post_csv_account(
  account: String,
  api_key: String,
  csv: String,
) -> wisp.Request {
  let file =
    simulate.FileUpload(
      file_name: "tent.csv",
      content_type: "text/csv",
      content: bit_array.from_string(csv),
    )
  simulate.request(http.Post, "/analyze")
  |> simulate.multipart_body(
    [
      #("stage", "flowering"),
      #("api_key", api_key),
      #("account", account),
    ],
    [#("csv", file)],
  )
}

fn post_csv(api_key: String, csv: String) -> wisp.Request {
  let file =
    simulate.FileUpload(
      file_name: "tent.csv",
      content_type: "text/csv",
      content: bit_array.from_string(csv),
    )
  simulate.request(http.Post, "/analyze")
  |> simulate.multipart_body([#("stage", "flowering"), #("api_key", api_key)], [
    #("csv", file),
  ])
}

fn post_analyze(api_key: String, readings: String) -> wisp.Request {
  simulate.request(http.Post, "/analyze")
  |> simulate.json_body(
    json.object([
      #("stage", json.string("flowering")),
      #("readings", json.string(readings)),
      #("api_key", json.string(api_key)),
    ]),
  )
}
