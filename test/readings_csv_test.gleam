import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/string
import gleeunit
import qcheck
import simplifile
import wisp

import grow_assist/readings_csv

pub fn main() {
  gleeunit.main()
}

const fixture =
  "time,temperature,humidity,ppfd,soil_moisture,vpd
2026-11-26T00:00:00Z,82,68,450,42,1.4
2026-11-26T00:05:00Z,83,70,440,41,1.5
2026-11-26T00:10:00Z,81,66,460,43,1.35
"

type Sample {
  Sample(
    temp_f: Option(Int),
    temp_c: Option(Int),
    humidity: Option(Int),
    ppfd: Option(Int),
    soil: Option(Int),
    extra: Option(String),
  )
}

pub fn fixture_file_parses_and_round_trips_test() {
  let assert Ok(priv) = wisp.priv_directory("grow_assist")
  let assert Ok(text) = simplifile.read(priv <> "/fixtures/tent-readings.csv")
  assert text == fixture
  let assert Ok(rows) = readings_csv.parse(text)
  assert list.length(rows) == 3
  let assert [first, _, _] = rows
  assert first.temperature == Some(readings_csv.Fahrenheit(82.0))
  assert first.humidity_pct == Some(68.0)
  assert first.ppfd == Some(450.0)
  assert first.soil_moisture == Some(readings_csv.SoilPercent(42.0))
  assert first.extras == [#("time", "2026-11-26T00:00:00Z"), #("vpd", "1.4")]
  let assert Ok(again) = readings_csv.parse(readings_csv.render(rows))
  assert again == rows
}

pub fn aliases_and_celsius_marker_are_accepted_test() {
  let csv =
    "temp_f,humidity %,light,soil moisture,co2
78,60%,500,30,800
25°C,70,400,28,700
"
  let assert Ok(rows) = readings_csv.parse(csv)
  let assert [first, second] = rows
  assert first.temperature == Some(readings_csv.Fahrenheit(78.0))
  assert first.humidity_pct == Some(60.0)
  assert first.ppfd == None
  assert first.light == Some("500")
  assert second.temperature == Some(readings_csv.Celsius(25.0))
  assert second.light == Some("400")
  assert list.any(first.extras, fn(extra) { extra == #("co2", "800") })
  let assert Ok(again) = readings_csv.parse(readings_csv.render(rows))
  assert again == rows
}

type CellExpect {
  Temperature(readings_csv.Temperature)
  Humidity(Float)
  Ppfd(Float)
  Light(String)
  Soil(Float)
  SoilKpa(String)
  Rejected
}

pub fn strict_cell_parses_or_rejects_test() {
  let cases = [
    #("temperature\n82\n", Temperature(readings_csv.Fahrenheit(82.0))),
    #("temperature\n-3.5\n", Temperature(readings_csv.Fahrenheit(-3.5))),
    #("temperature\n+25.0\n", Temperature(readings_csv.Fahrenheit(25.0))),
    #("temperature\n25.5\n", Temperature(readings_csv.Fahrenheit(25.5))),
    #("temperature\n25°C\n", Temperature(readings_csv.Celsius(25.0))),
    #("temperature\n25 °C\n", Temperature(readings_csv.Celsius(25.0))),
    #("temperature\n25° C\n", Temperature(readings_csv.Celsius(25.0))),
    #("temp_c\n82°F\n", Temperature(readings_csv.Fahrenheit(82.0))),
    #("temp_f,temp_c\n25°C,30\n", Temperature(readings_csv.Celsius(30.0))),
    #("temp_f,temp_c\nn/a,28\n", Temperature(readings_csv.Celsius(28.0))),
    #("humidity\n60%\n", Humidity(60.0)),
    #("humidity\n60 %\n", Humidity(60.0)),
    #("soil moisture\n42%\n", Soil(42.0)),
    #("ppfd\n450\n", Ppfd(450.0)),
    #("ppfd\n450.5\n", Ppfd(450.5)),
    #("light\n12000\n", Light("12000")),
    #("temperature\n25 degrees C\n", Temperature(readings_csv.Celsius(25.0))),
    #("temperature\n25 c\n", Temperature(readings_csv.Celsius(25.0))),
    #("temperature\n25C\n", Temperature(readings_csv.Celsius(25.0))),
    #("temperature\n82 F\n", Temperature(readings_csv.Fahrenheit(82.0))),
    #(
      "temp_c\n82 degrees Fahrenheit\n",
      Temperature(readings_csv.Fahrenheit(82.0)),
    ),
    #("humidity\n68% RH\n", Humidity(68.0)),
    #("light\n12000lux\n", Light("12000lux")),
    #("light\n12000 lux\n", Light("12000 lux")),
    #("light\n\"12,000 lux\"\n", Light("12,000 lux")),
    #("ppfd\n450µmol\n", Ppfd(450.0)),
    #("soil moisture\n12 kPa\n", SoilKpa("12 kPa")),
    #("humidity\n1.2 kPa\n", Rejected),
    #("ppfd\n800 kPa\n", Rejected),
    #("temperature\n\"25,5 °C\"\n", Rejected),
    #("temperature\n\"25,5\"\n", Rejected),
    #("ppfd\n\"12,000\"\n", Rejected),
    #("temperature\n25°C / 77°F\n", Rejected),
    #("temperature\n25 degrees C (77 F)\n", Rejected),
    #("temp_c\n77°F / 25°C\n", Rejected),
    #("ppfd\n1.5e2\n", Rejected),
    #("ppfd\n1e3\n", Rejected),
    #("temperature\n.5°C\n", Rejected),
    #("temperature\n-.5°C\n", Rejected),
    #("temperature\n22 (canopy)\n", Rejected),
    #("humidity,temperature\n60,\"25,5\"\n", Rejected),
  ]
  list.each(cases, fn(case_) {
    let #(csv, expect) = case_
    case expect {
      Rejected -> {
        assert readings_csv.parse(csv) == Error(readings_csv.BadField)
      }
      _ -> {
        let assert Ok(rows) = readings_csv.parse(csv)
        let assert [row] = rows
        assert_cell(row, expect)
      }
    }
  })
  let assert Ok(rows) = readings_csv.parse("temp_f,temp_c\n25°C,30\n")
  let rendered = readings_csv.render(rows)
  assert string.contains(rendered, "temperature_c")
  assert !string.contains(rendered, "temperature_f")
}

fn assert_cell(row: readings_csv.Reading, expect: CellExpect) -> Nil {
  case expect {
    Temperature(temperature) -> {
      assert row.temperature == Some(temperature)
    }
    Humidity(value) -> {
      assert row.humidity_pct == Some(value)
    }
    Ppfd(value) -> {
      assert row.ppfd == Some(value)
    }
    Light(value) -> {
      assert row.light == Some(value)
    }
    Soil(value) -> {
      assert row.soil_moisture == Some(readings_csv.SoilPercent(value))
    }
    SoilKpa(text) -> {
      let rendered = readings_csv.render([row])
      assert string.contains(rendered, "soil_moisture")
      assert string.contains(rendered, text)
      let assert Ok(again) = readings_csv.parse(rendered)
      assert again == [row]
    }
    Rejected -> panic as "a rejected cell was parsed"
  }
}

pub fn light_text_keeps_humidity_on_the_same_row_test() {
  let assert Ok(rows) = readings_csv.parse("light,humidity\n12000lux,60\n")
  let assert [row] = rows
  assert row.light == Some("12000lux")
  assert row.humidity_pct == Some(60.0)
}

pub fn vpd_kpa_stays_beside_humidity_test() {
  let assert Ok(rows) = readings_csv.parse("vpd,humidity\n1.4 kPa,60\n")
  let assert [row] = rows
  assert row.humidity_pct == Some(60.0)
  assert row.extras == [#("vpd", "1.4 kPa")]
}

pub fn light_without_a_number_is_not_a_reading_test() {
  assert readings_csv.parse("light\nn/a\n") == Error(readings_csv.NoReadings)
  assert readings_csv.parse("lux\n-\n") == Error(readings_csv.NoReadings)
  let assert Ok(rows) = readings_csv.parse("humidity,light\n60,n/a\n")
  let assert [row] = rows
  assert row.humidity_pct == Some(60.0)
  assert row.light == None
}

pub fn fahrenheit_column_wins_when_both_units_are_present_test() {
  let assert Ok(celsius_first) = readings_csv.parse("temp_c,temp_f\n28,82\n")
  let assert [row] = celsius_first
  assert row.temperature == Some(readings_csv.Fahrenheit(82.0))
  let rendered = readings_csv.render(celsius_first)
  assert string.contains(rendered, "temperature_f")
  assert !string.contains(rendered, "temperature_c")
  let assert Ok(fahrenheit_first) = readings_csv.parse("temp_f,temp_c\n82,28\n")
  assert fahrenheit_first == celsius_first
  let assert Ok(celsius_only) = readings_csv.parse("temp_c\n28\n")
  let assert [only] = celsius_only
  assert only.temperature == Some(readings_csv.Celsius(28.0))
}

pub fn lux_stays_light_when_ppfd_is_also_present_test() {
  let csv =
    "light,ppfd
12000,350
"
  let assert Ok(rows) = readings_csv.parse(csv)
  let assert [row] = rows
  assert row.light == Some("12000")
  assert row.ppfd == Some(350.0)
  let rendered = readings_csv.render(rows)
  assert string.contains(rendered, "12000")
  assert string.contains(rendered, "350")
  let assert Ok(again) = readings_csv.parse(rendered)
  assert again == rows
}

pub fn attached_temperature_units_are_kept_test() {
  let csv =
    "temperature
25°C
82°F
"
  let assert Ok(rows) = readings_csv.parse(csv)
  assert list.map(rows, fn(row) { row.temperature })
    == [
      Some(readings_csv.Celsius(25.0)),
      Some(readings_csv.Fahrenheit(82.0)),
    ]
}

pub fn quoted_note_can_span_lines_test() {
  let csv =
    "humidity,note
55,\"Fan on
Door closed\"
"
  let assert Ok(rows) = readings_csv.parse(csv)
  let assert [row] = rows
  assert row.humidity_pct == Some(55.0)
  assert row.extras == [#("note", "Fan on\nDoor closed")]
  let assert Ok(again) = readings_csv.parse(readings_csv.render(rows))
  assert again == rows
}

pub fn quoted_extra_with_a_comma_round_trips_test() {
  let csv =
    "temperature,note
82,\"a,b\"
"
  let assert Ok(rows) = readings_csv.parse(csv)
  let assert [row] = rows
  assert row.extras == [#("note", "a,b")]
  let assert Ok(again) = readings_csv.parse(readings_csv.render(rows))
  assert again == rows
}

pub fn garbage_without_a_known_column_is_rejected_test() {
  assert readings_csv.parse("hello\nthis is not a csv")
    == Error(readings_csv.NoKnownColumn)
  assert readings_csv.parse("foo,bar\n1,2") == Error(readings_csv.NoKnownColumn)
  assert readings_csv.parse("temperature\n") == Error(readings_csv.NoReadings)
  assert readings_csv.parse("\"unterminated") == Error(readings_csv.Unreadable)
  assert readings_csv.parse("") == Error(readings_csv.NoReadings)
}

pub fn generated_rows_round_trip_test() {
  let samples =
    qcheck.bounded_int(1, 4)
    |> qcheck.then(qcheck.fixed_length_list_from(sample_generator(), _))
    |> qcheck.map(list.map(_, ensure_known))
  use samples <- qcheck.given(samples)
  let assert Ok(rows) = readings_csv.parse(sample_csv(samples))
  let assert Ok(again) = readings_csv.parse(readings_csv.render(rows))
  assert again == rows
  list.zip(samples, rows)
  |> list.each(fn(pair) {
    let #(sample, row) = pair
    assert row.temperature == expected_temperature(sample)
    assert row.humidity_pct == float_of(sample.humidity)
    assert row.ppfd == float_of(sample.ppfd)
    assert row.soil_moisture
      == option.map(sample.soil, fn(value) {
        readings_csv.SoilPercent(int.to_float(value))
      })
    assert row.light == None
    assert row.extras == extra_of(sample)
  })
}

pub fn digit_garbage_is_rejected_test() {
  use text <- qcheck.given(qcheck.string_from(qcheck.ascii_digit_codepoint()))
  case readings_csv.parse(text) {
    Error(_) -> Nil
    Ok(_) -> panic as "digits parsed as tent readings"
  }
}

pub fn unknown_columns_are_rejected_test() {
  let header =
    qcheck.non_empty_string_from(qcheck.lowercase_ascii_codepoint())
    |> qcheck.map(fn(word) { "x" <> word })
  let table =
    qcheck.bounded_int(1, 3)
    |> qcheck.then(qcheck.fixed_length_list_from(header, _))
    |> qcheck.then(fn(headers) {
      let cell = qcheck.bounded_int(0, 50) |> qcheck.map(int.to_string)
      qcheck.bounded_int(1, 3)
      |> qcheck.then(fn(height) {
        qcheck.fixed_length_list_from(
          qcheck.fixed_length_list_from(cell, list.length(headers)),
          height,
        )
        |> qcheck.map(fn(rows) { #(headers, rows) })
      })
    })
  use #(headers, rows) <- qcheck.given(table)
  let csv =
    [string.join(headers, ","), ..list.map(rows, string.join(_, ","))]
    |> string.join("\n")
  assert readings_csv.parse(csv) == Error(readings_csv.NoKnownColumn)
}

fn sample_generator() -> qcheck.Generator(Sample) {
  qcheck.tuple6(
    qcheck.option_from(qcheck.bounded_int(32, 100)),
    qcheck.option_from(qcheck.bounded_int(10, 40)),
    qcheck.option_from(qcheck.bounded_int(20, 90)),
    qcheck.option_from(qcheck.bounded_int(0, 1500)),
    qcheck.option_from(qcheck.bounded_int(0, 100)),
    qcheck.option_from(
      qcheck.non_empty_string_from(qcheck.lowercase_ascii_codepoint()),
    ),
  )
  |> qcheck.map(fn(values) {
    let #(temp_f, temp_c, humidity, ppfd, soil, extra) = values
    Sample(temp_f:, temp_c:, humidity:, ppfd:, soil:, extra:)
  })
}

fn ensure_known(sample: Sample) -> Sample {
  case sample.temp_f, sample.temp_c, sample.humidity, sample.ppfd, sample.soil {
    None, None, None, None, None -> Sample(..sample, humidity: Some(55))
    _, _, _, _, _ -> sample
  }
}

fn sample_csv(samples: List(Sample)) -> String {
  let lines =
    list.map(samples, fn(sample) {
      string.join(
        [
          cell(sample.temp_f),
          cell(sample.temp_c),
          cell(sample.humidity),
          cell(sample.ppfd),
          cell(sample.soil),
          case sample.extra {
            Some(value) -> value
            None -> ""
          },
        ],
        ",",
      )
    })
  string.join(
    [
      "temperature_f,temperature_c,humidity_pct,ppfd,soil_moisture,note",
      ..lines
    ],
    "\n",
  )
}

fn expected_temperature(sample: Sample) -> Option(readings_csv.Temperature) {
  case sample.temp_f, sample.temp_c {
    Some(value), _ -> Some(readings_csv.Fahrenheit(int.to_float(value)))
    None, Some(value) -> Some(readings_csv.Celsius(int.to_float(value)))
    None, None -> None
  }
}

fn float_of(value: Option(Int)) -> Option(Float) {
  option.map(value, int.to_float)
}

fn extra_of(sample: Sample) -> List(#(String, String)) {
  case sample.extra {
    Some(value) -> [#("note", value)]
    None -> []
  }
}

fn cell(value: Option(Int)) -> String {
  case value {
    Some(value) -> int.to_string(value)
    None -> ""
  }
}
