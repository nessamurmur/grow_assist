//// A tent CSV parsed into rows the recommendation prompt can use.
////
//// Temperature, humidity, light, PPFD, and soil moisture are the columns
//// the previous app accepted. Light stays light, including a lux unit.
//// PPFD stays PPFD. Other columns stay on the row. A file that has none
//// of those columns, or no reading, is rejected.

import gleam/float
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import gleam/string
import simplifile

const max_bytes = 1_048_576

const max_rows = 5000

pub type Temperature {
  Fahrenheit(Float)
  Celsius(Float)
}

pub type Reading {
  Reading(
    temperature: Option(Temperature),
    humidity_pct: Option(Float),
    ppfd: Option(Float),
    light: Option(String),
    soil_moisture_pct: Option(Float),
    extras: List(#(String, String)),
  )
}

pub type CsvError {
  Unreadable
  NoReadings
  NoKnownColumn
  TooLarge
}

type Column {
  TempF
  TempC
  Humidity
  Ppfd
  Light
  Soil
  Extra(String)
}

type Unit {
  CelsiusUnit
  FahrenheitUnit
  NoUnit
}

pub fn parse_file(path: String) -> Result(List(Reading), CsvError) {
  case simplifile.file_info(path) {
    Error(error) -> Error(unreadable(error))
    Ok(info) ->
      case info.size > max_bytes {
        True -> Error(TooLarge)
        False ->
          case simplifile.read(path) {
            Error(error) -> Error(unreadable(error))
            Ok(text) -> parse(text)
          }
      }
  }
}

pub fn parse(text: String) -> Result(List(Reading), CsvError) {
  case string.byte_size(text) > max_bytes {
    True -> Error(TooLarge)
    False -> parse_text(text)
  }
}

pub fn render(rows: List(Reading)) -> String {
  let headers = headers(rows)
  let lines = [
    join(headers),
    ..list.map(rows, fn(row) { join(cells(headers, row)) })
  ]
  string.join(lines, "\n")
}

fn unreadable(_error: simplifile.FileError) -> CsvError {
  Unreadable
}

fn parse_text(text: String) -> Result(List(Reading), CsvError) {
  let text =
    text
    |> strip_bom
    |> string.replace("\r\n", "\n")
    |> string.replace("\r", "\n")
    |> string.trim
  case text == "" {
    True -> Error(NoReadings)
    False ->
      case records(string.to_graphemes(text), False, "", [], []) {
        Error(Nil) -> Error(Unreadable)
        Ok(table) ->
          case list.length(table) > max_rows + 1 {
            True -> Error(TooLarge)
            False -> interpret(table)
          }
      }
  }
}

fn strip_bom(text: String) -> String {
  case string.starts_with(text, "\u{feff}") {
    True -> string.drop_start(text, 1)
    False -> text
  }
}

fn interpret(table: List(List(String))) -> Result(List(Reading), CsvError) {
  case table {
    [] -> Error(NoReadings)
    [header, ..rest] -> readings_from(header, rest)
  }
}

fn readings_from(
  header: List(String),
  rest: List(List(String)),
) -> Result(List(Reading), CsvError) {
  let columns = list.map(header, column)
  case list.any(columns, known_column) {
    False -> Error(NoKnownColumn)
    True -> non_empty(list.filter_map(rest, reading_from(_, columns)))
  }
}

fn non_empty(rows: List(Reading)) -> Result(List(Reading), CsvError) {
  case rows {
    [] -> Error(NoReadings)
    _ -> Ok(rows)
  }
}

fn known_column(column: Column) -> Bool {
  case column {
    Extra(_) -> False
    _ -> True
  }
}

fn column(header: String) -> Column {
  case normalize(header) {
    "temperature"
    | "temp"
    | "tempf"
    | "temperaturef"
    | "airtemp"
    | "airtemperature"
    | "tempfahrenheit"
    | "temperaturefahrenheit" -> TempF
    "tempc" | "temperaturec" | "tempcelsius" | "temperaturecelsius" -> TempC
    "humidity"
    | "humiditypct"
    | "rh"
    | "relativehumidity"
    | "humiditypercent"
    | "hum" -> Humidity
    "ppfd" | "lightppfd" | "par" | "umol" | "ppfdumolm2s" -> Ppfd
    "light" | "lux" | "lightlux" | "lightintensity" -> Light
    "soilmoisture"
    | "soilmoisturepct"
    | "soil"
    | "moisture"
    | "vwc"
    | "soilmoist" -> Soil
    _ -> Extra(string.trim(header))
  }
}

fn normalize(name: String) -> String {
  name
  |> string.lowercase
  |> string.to_graphemes
  |> list.filter(alphanumeric)
  |> string.concat
}

fn alphanumeric(char: String) -> Bool {
  case char {
    "a"
    | "b"
    | "c"
    | "d"
    | "e"
    | "f"
    | "g"
    | "h"
    | "i"
    | "j"
    | "k"
    | "l"
    | "m"
    | "n"
    | "o"
    | "p"
    | "q"
    | "r"
    | "s"
    | "t"
    | "u"
    | "v"
    | "w"
    | "x"
    | "y"
    | "z"
    | "0"
    | "1"
    | "2"
    | "3"
    | "4"
    | "5"
    | "6"
    | "7"
    | "8"
    | "9" -> True
    _ -> False
  }
}

fn reading_from(
  cells: List(String),
  columns: List(Column),
) -> Result(Reading, Nil) {
  let cells = pad(cells, list.length(columns))
  list.zip(columns, cells)
  |> list.fold(empty_draft(), apply_cell)
  |> finish_draft
}

type Draft {
  Draft(
    temp_f: Option(Temperature),
    temp_c: Option(Temperature),
    humidity_pct: Option(Float),
    ppfd: Option(Float),
    light: Option(String),
    soil_moisture_pct: Option(Float),
    extras: List(#(String, String)),
  )
}

fn empty_draft() -> Draft {
  Draft(
    temp_f: None,
    temp_c: None,
    humidity_pct: None,
    ppfd: None,
    light: None,
    soil_moisture_pct: None,
    extras: [],
  )
}

fn finish_draft(draft: Draft) -> Result(Reading, Nil) {
  let reading =
    Reading(
      temperature: preferred_temperature(draft),
      humidity_pct: draft.humidity_pct,
      ppfd: draft.ppfd,
      light: draft.light,
      soil_moisture_pct: draft.soil_moisture_pct,
      extras: draft.extras,
    )
  case has_known(reading) {
    True -> Ok(reading)
    False -> Error(Nil)
  }
}

// A Fahrenheit column wins when its cell parses as Fahrenheit. An explicit
// Celsius unit in that column contradicts the column, so the Celsius column
// is kept instead of being hidden.
fn preferred_temperature(draft: Draft) -> Option(Temperature) {
  case draft.temp_f, draft.temp_c {
    Some(Celsius(_)), Some(fallback) -> Some(fallback)
    Some(temperature), _ -> Some(temperature)
    None, fallback -> fallback
  }
}

fn pad(cells: List(String), width: Int) -> List(String) {
  case list.length(cells) >= width {
    True -> list.take(cells, width)
    False -> list.append(cells, list.repeat("", width - list.length(cells)))
  }
}

fn apply_cell(draft: Draft, pair: #(Column, String)) -> Draft {
  let #(column, raw) = pair
  let raw = string.trim(raw)
  case column {
    TempF -> set_temp_f(draft, parsed_temperature(raw, False))
    TempC -> set_temp_c(draft, parsed_temperature(raw, True))
    Humidity -> set_humidity(draft, measured(raw))
    Ppfd -> set_ppfd(draft, measured(raw))
    Light -> set_light(draft, raw)
    Soil -> set_soil(draft, measured(raw))
    Extra(name) -> set_extra(draft, string.trim(name), raw)
  }
}

fn set_temp_f(draft: Draft, next: Result(Temperature, Nil)) -> Draft {
  case draft.temp_f, next {
    None, Ok(temperature) -> Draft(..draft, temp_f: Some(temperature))
    _, _ -> draft
  }
}

fn set_temp_c(draft: Draft, next: Result(Temperature, Nil)) -> Draft {
  case draft.temp_c, next {
    None, Ok(temperature) -> Draft(..draft, temp_c: Some(temperature))
    _, _ -> draft
  }
}

fn set_humidity(draft: Draft, next: Result(Float, Nil)) -> Draft {
  case draft.humidity_pct, next {
    None, Ok(value) -> Draft(..draft, humidity_pct: Some(value))
    _, _ -> draft
  }
}

fn set_ppfd(draft: Draft, next: Result(Float, Nil)) -> Draft {
  case draft.ppfd, next {
    None, Ok(value) -> Draft(..draft, ppfd: Some(value))
    _, _ -> draft
  }
}

fn set_light(draft: Draft, raw: String) -> Draft {
  case draft.light, measured(raw) {
    None, Ok(_) -> Draft(..draft, light: Some(raw))
    _, _ -> draft
  }
}

fn set_soil(draft: Draft, next: Result(Float, Nil)) -> Draft {
  case draft.soil_moisture_pct, next {
    None, Ok(value) -> Draft(..draft, soil_moisture_pct: Some(value))
    _, _ -> draft
  }
}

fn set_extra(draft: Draft, name: String, raw: String) -> Draft {
  case name == "" || raw == "" {
    True -> draft
    False ->
      case list.key_find(draft.extras, name) {
        Ok(_) -> draft
        Error(Nil) ->
          Draft(..draft, extras: list.append(draft.extras, [#(name, raw)]))
      }
  }
}

fn parsed_temperature(
  raw: String,
  column_is_celsius: Bool,
) -> Result(Temperature, Nil) {
  case parse_cell(raw) {
    Error(Nil) -> Error(Nil)
    Ok(#(value, unit)) -> Ok(temperature_from(value, unit, column_is_celsius))
  }
}

fn temperature_from(
  value: Float,
  unit: Unit,
  column_is_celsius: Bool,
) -> Temperature {
  let celsius = case unit {
    CelsiusUnit -> True
    FahrenheitUnit -> False
    NoUnit -> column_is_celsius
  }
  case celsius {
    True -> Celsius(value)
    False -> Fahrenheit(value)
  }
}

fn measured(raw: String) -> Result(Float, Nil) {
  result.map(parse_cell(raw), fn(cell) {
    let #(value, _unit) = cell
    value
  })
}

// One reading of a cell: the first number, with thousands separators removed,
// and any temperature unit written elsewhere in the cell. An explicit unit
// wins over the column. A cell with no number does not count.
fn parse_cell(raw: String) -> Result(#(Float, Unit), Nil) {
  case find_number(string.to_graphemes(strip_thousands(string.trim(raw))), "") {
    Error(Nil) -> Error(Nil)
    Ok(#(before, digits, after)) ->
      case parse_numeric(digits) {
        Error(Nil) -> Error(Nil)
        Ok(value) -> Ok(#(value, unit_in(before <> after)))
      }
  }
}

fn strip_thousands(text: String) -> String {
  drop_thousands_commas(string.to_graphemes(text), False, "")
}

fn drop_thousands_commas(
  chars: List(String),
  prev_digit: Bool,
  acc: String,
) -> String {
  case chars {
    [",", next, ..rest] ->
      case prev_digit && digit(next) {
        True -> drop_thousands_commas([next, ..rest], True, acc)
        False -> drop_thousands_commas([next, ..rest], digit(next), acc <> ",")
      }
    [char, ..rest] -> drop_thousands_commas(rest, digit(char), acc <> char)
    [] -> acc
  }
}

fn find_number(
  chars: List(String),
  before: String,
) -> Result(#(String, String, String), Nil) {
  case chars {
    [] -> Error(Nil)
    ["-", next, ..rest] ->
      case digit(next) {
        True -> read_number([next, ..rest], "-", before, False)
        False -> find_number([next, ..rest], before <> "-")
      }
    [char, ..rest] ->
      case digit(char) {
        True -> read_number(chars, "", before, False)
        False -> find_number(rest, before <> char)
      }
  }
}

fn read_number(
  chars: List(String),
  digits: String,
  before: String,
  dotted: Bool,
) -> Result(#(String, String, String), Nil) {
  case chars {
    [".", ..rest] if !dotted -> read_number(rest, digits <> ".", before, True)
    [char, ..rest] ->
      case digit(char) {
        True -> read_number(rest, digits <> char, before, dotted)
        False -> finish_number(digits, before, chars)
      }
    [] -> finish_number(digits, before, [])
  }
}

fn finish_number(
  digits: String,
  before: String,
  after: List(String),
) -> Result(#(String, String, String), Nil) {
  case digits == "" || digits == "." || digits == "-" {
    True -> Error(Nil)
    False -> Ok(#(before, digits, string.concat(after)))
  }
}

fn parse_numeric(digits: String) -> Result(Float, Nil) {
  let digits = case string.ends_with(digits, ".") {
    True -> string.drop_end(digits, 1)
    False -> digits
  }
  float.parse(digits)
  |> result.or(result.map(int.parse(digits), int.to_float))
}

fn unit_in(rest: String) -> Unit {
  let words = words_of(rest)
  case list.any(words, celsius_word), list.any(words, fahrenheit_word) {
    True, False -> CelsiusUnit
    False, True -> FahrenheitUnit
    _, _ -> NoUnit
  }
}

fn celsius_word(word: String) -> Bool {
  word == "c" || word == "celsius"
}

fn fahrenheit_word(word: String) -> Bool {
  word == "f" || word == "fahrenheit"
}

fn words_of(text: String) -> List(String) {
  collect_words(string.to_graphemes(string.lowercase(text)), "", [])
}

fn collect_words(
  chars: List(String),
  current: String,
  acc: List(String),
) -> List(String) {
  case chars {
    [] ->
      case current == "" {
        True -> list.reverse(acc)
        False -> list.reverse([current, ..acc])
      }
    [char, ..rest] ->
      case letter(char) {
        True -> collect_words(rest, current <> char, acc)
        False ->
          case current == "" {
            True -> collect_words(rest, "", acc)
            False -> collect_words(rest, "", [current, ..acc])
          }
      }
  }
}

fn digit(char: String) -> Bool {
  case char {
    "0" | "1" | "2" | "3" | "4" | "5" | "6" | "7" | "8" | "9" -> True
    _ -> False
  }
}

fn letter(char: String) -> Bool {
  case char {
    "a"
    | "b"
    | "c"
    | "d"
    | "e"
    | "f"
    | "g"
    | "h"
    | "i"
    | "j"
    | "k"
    | "l"
    | "m"
    | "n"
    | "o"
    | "p"
    | "q"
    | "r"
    | "s"
    | "t"
    | "u"
    | "v"
    | "w"
    | "x"
    | "y"
    | "z" -> True
    _ -> False
  }
}

fn has_known(reading: Reading) -> Bool {
  reading.temperature != None
  || reading.humidity_pct != None
  || reading.ppfd != None
  || reading.light != None
  || reading.soil_moisture_pct != None
}

fn headers(rows: List(Reading)) -> List(String) {
  let known =
    []
    |> push_header("temperature_f", list.any(rows, has_fahrenheit))
    |> push_header("temperature_c", list.any(rows, has_celsius))
    |> push_header("humidity_pct", list.any(rows, has_humidity))
    |> push_header("ppfd", list.any(rows, has_ppfd))
    |> push_header("light", list.any(rows, has_light))
    |> push_header("soil_moisture", list.any(rows, has_soil))
  list.append(known, extra_names(rows))
}

fn push_header(
  headers: List(String),
  name: String,
  present: Bool,
) -> List(String) {
  case present {
    True -> list.append(headers, [name])
    False -> headers
  }
}

fn has_fahrenheit(row: Reading) -> Bool {
  case row.temperature {
    Some(Fahrenheit(_)) -> True
    _ -> False
  }
}

fn has_celsius(row: Reading) -> Bool {
  case row.temperature {
    Some(Celsius(_)) -> True
    _ -> False
  }
}

fn has_humidity(row: Reading) -> Bool {
  row.humidity_pct != None
}

fn has_ppfd(row: Reading) -> Bool {
  row.ppfd != None
}

fn has_light(row: Reading) -> Bool {
  row.light != None
}

fn has_soil(row: Reading) -> Bool {
  row.soil_moisture_pct != None
}

fn extra_names(rows: List(Reading)) -> List(String) {
  list.fold(rows, [], fn(names, row) {
    list.fold(row.extras, names, fn(names, extra) {
      let #(name, _) = extra
      case list.contains(names, name) {
        True -> names
        False -> list.append(names, [name])
      }
    })
  })
}

fn cells(headers: List(String), row: Reading) -> List(String) {
  list.map(headers, cell_value(_, row))
}

fn cell_value(header: String, row: Reading) -> String {
  case header {
    "temperature_f" -> temperature_cell(row, False)
    "temperature_c" -> temperature_cell(row, True)
    "humidity_pct" -> optional_float(row.humidity_pct)
    "ppfd" -> optional_float(row.ppfd)
    "light" -> optional_text(row.light)
    "soil_moisture" -> optional_float(row.soil_moisture_pct)
    name -> extra_value(row.extras, name)
  }
}

fn temperature_cell(row: Reading, celsius: Bool) -> String {
  case row.temperature {
    Some(Fahrenheit(value)) if !celsius -> format_float(value)
    Some(Celsius(value)) if celsius -> format_float(value)
    _ -> ""
  }
}

fn optional_float(value: Option(Float)) -> String {
  case value {
    Some(value) -> format_float(value)
    None -> ""
  }
}

fn optional_text(value: Option(String)) -> String {
  case value {
    Some(value) -> value
    None -> ""
  }
}

fn extra_value(extras: List(#(String, String)), name: String) -> String {
  list.key_find(extras, name)
  |> result.unwrap("")
}

fn format_float(value: Float) -> String {
  let whole = float.round(value)
  case int.to_float(whole) == value {
    True -> int.to_string(whole)
    False -> float.to_string(value)
  }
}

fn join(cells: List(String)) -> String {
  cells
  |> list.map(escape)
  |> string.join(",")
}

fn escape(value: String) -> String {
  let quote =
    string.contains(value, ",")
    || string.contains(value, "\"")
    || string.contains(value, "\n")
  case quote {
    False -> value
    True -> "\"" <> string.replace(value, each: "\"", with: "\"\"") <> "\""
  }
}

fn records(
  chars: List(String),
  quoted: Bool,
  field: String,
  fields: List(String),
  rows: List(List(String)),
) -> Result(List(List(String)), Nil) {
  case chars {
    [] ->
      case quoted {
        True -> Error(Nil)
        False -> Ok(list.reverse(push_row(field, fields, rows)))
      }
    ["\"", ..rest] -> close_quote(rest, quoted, field, fields, rows)
    [",", ..rest] ->
      case quoted {
        True -> records(rest, True, field <> ",", fields, rows)
        False -> records(rest, False, "", [field, ..fields], rows)
      }
    ["\n", ..rest] ->
      case quoted {
        True -> records(rest, True, field <> "\n", fields, rows)
        False -> records(rest, False, "", [], push_row(field, fields, rows))
      }
    [char, ..rest] -> records(rest, quoted, field <> char, fields, rows)
  }
}

fn close_quote(
  rest: List(String),
  quoted: Bool,
  field: String,
  fields: List(String),
  rows: List(List(String)),
) -> Result(List(List(String)), Nil) {
  case quoted {
    False ->
      case field == "" {
        True -> records(rest, True, "", fields, rows)
        False -> Error(Nil)
      }
    True ->
      case rest {
        ["\"", ..more] -> records(more, True, field <> "\"", fields, rows)
        [",", ..more] -> records(more, False, "", [field, ..fields], rows)
        ["\n", ..more] ->
          records(more, False, "", [], push_row(field, fields, rows))
        [] -> Ok(list.reverse(push_row(field, fields, rows)))
        _ -> Error(Nil)
      }
  }
}

fn push_row(
  field: String,
  fields: List(String),
  rows: List(List(String)),
) -> List(List(String)) {
  [list.reverse([field, ..fields]), ..rows]
}
