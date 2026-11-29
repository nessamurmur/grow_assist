//// A tent CSV parsed into rows the recommendation prompt can use.
////
//// Temperature, humidity, light, PPFD, and soil moisture are the columns
//// the previous app accepted. Other columns stay on the row. A file that
//// has none of those columns, or no reading, is rejected.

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

pub type SoilMoisture {
  SoilPercent(Float)
  SoilKpa(String)
}

pub type Reading {
  Reading(
    temperature: Option(Temperature),
    humidity_pct: Option(Float),
    ppfd: Option(Float),
    light: Option(String),
    soil_moisture: Option(SoilMoisture),
    extras: List(#(String, String)),
  )
}

pub type CsvError {
  Unreadable
  NoReadings
  NoKnownColumn
  TooLarge
  BadField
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

type Suffix {
  Bare
  DegC
  DegF
  Percent
  Kpa
  Umol
}

type Read {
  Ignore
  Invalid
  Temp(Temperature)
  Amount(Float)
  KpaText(String)
  Text(String)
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
    True ->
      case
        list.try_fold(rest, [], fn(rows, cells) {
          add_row(rows, cells, columns)
        })
      {
        Error(Nil) -> Error(BadField)
        Ok(rows) -> non_empty(list.reverse(rows))
      }
  }
}

fn add_row(
  rows: List(Reading),
  cells: List(String),
  columns: List(Column),
) -> Result(List(Reading), Nil) {
  case reading_from(cells, columns) {
    Error(Nil) -> Error(Nil)
    Ok(None) -> Ok(rows)
    Ok(Some(reading)) -> Ok([reading, ..rows])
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
) -> Result(Option(Reading), Nil) {
  let cells = pad(cells, list.length(columns))
  case list.try_fold(list.zip(columns, cells), empty_draft(), apply_cell) {
    Error(Nil) -> Error(Nil)
    Ok(draft) ->
      case finish_draft(draft) {
        Ok(reading) -> Ok(Some(reading))
        Error(Nil) -> Ok(None)
      }
  }
}

type Draft {
  Draft(
    temp_f: Option(Temperature),
    temp_c: Option(Temperature),
    humidity_pct: Option(Float),
    ppfd: Option(Float),
    light: Option(String),
    soil_moisture: Option(SoilMoisture),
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
    soil_moisture: None,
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
      soil_moisture: draft.soil_moisture,
      extras: draft.extras,
    )
  case has_known(reading) {
    True -> Ok(reading)
    False -> Error(Nil)
  }
}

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

fn apply_cell(draft: Draft, pair: #(Column, String)) -> Result(Draft, Nil) {
  let #(column, raw) = pair
  let raw = string.trim(raw)
  case column {
    Extra(name) -> Ok(set_extra(draft, string.trim(name), raw))
    _ ->
      case cell_read(raw, column) {
        Ignore -> Ok(draft)
        Invalid -> Error(Nil)
        Temp(temperature) ->
          case column {
            TempF -> Ok(set_temp_f(draft, Ok(temperature)))
            TempC -> Ok(set_temp_c(draft, Ok(temperature)))
            _ -> Ok(draft)
          }
        Amount(value) ->
          case column {
            Humidity -> Ok(set_humidity(draft, Ok(value)))
            Ppfd -> Ok(set_ppfd(draft, Ok(value)))
            Soil -> Ok(set_soil(draft, Ok(SoilPercent(value))))
            _ -> Ok(draft)
          }
        KpaText(text) -> Ok(set_soil(draft, Ok(SoilKpa(text))))
        Text(text) -> Ok(set_light(draft, text))
      }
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
  case draft.light {
    None -> Draft(..draft, light: Some(raw))
    Some(_) -> draft
  }
}

fn set_soil(draft: Draft, next: Result(SoilMoisture, Nil)) -> Draft {
  case draft.soil_moisture, next {
    None, Ok(value) -> Draft(..draft, soil_moisture: Some(value))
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

fn cell_read(raw: String, column: Column) -> Read {
  case raw, column {
    "", _ -> Ignore
    _, Light -> light_text(raw)
    _, _ -> measured(raw, column)
  }
}

fn light_text(raw: String) -> Read {
  case list.any(string.to_graphemes(raw), digit) {
    True -> Text(raw)
    False -> Ignore
  }
}

fn measured(raw: String, column: Column) -> Read {
  case strict_decimal(raw) {
    Error(Nil) ->
      case list.any(string.to_graphemes(raw), digit) {
        True -> Invalid
        False -> Ignore
      }
    Ok(#(value, suffix)) -> accepted(column, raw, value, suffix)
  }
}

fn accepted(column: Column, raw: String, value: Float, suffix: Suffix) -> Read {
  case column, suffix {
    TempF, Bare -> Temp(Fahrenheit(value))
    TempC, Bare -> Temp(Celsius(value))
    TempF, DegC | TempC, DegC -> Temp(Celsius(value))
    TempF, DegF | TempC, DegF -> Temp(Fahrenheit(value))
    Humidity, Bare | Humidity, Percent | Soil, Bare | Soil, Percent ->
      Amount(value)
    Soil, Kpa -> KpaText(raw)
    Ppfd, Bare | Ppfd, Umol -> Amount(value)
    Light, Bare -> Text(raw)
    _, _ -> Invalid
  }
}

fn strict_decimal(text: String) -> Result(#(Float, Suffix), Nil) {
  let chars = string.to_graphemes(text)
  use #(sign, chars) <- result.try(optional_sign(chars))
  use #(whole, chars) <- result.try(take_digits(chars, ""))
  use #(fraction, chars) <- result.try(optional_fraction(chars))
  use suffix <- result.try(one_suffix(skip_spaces(chars)))
  use value <- result.try(to_float(sign <> whole <> fraction))
  Ok(#(value, suffix))
}

fn optional_sign(chars: List(String)) -> Result(#(String, List(String)), Nil) {
  case chars {
    ["-", ..rest] -> Ok(#("-", rest))
    ["+", ..rest] -> Ok(#("", rest))
    _ -> Ok(#("", chars))
  }
}

fn take_digits(
  chars: List(String),
  acc: String,
) -> Result(#(String, List(String)), Nil) {
  case chars {
    [char, ..rest] ->
      case digit(char) {
        True -> take_digits(rest, acc <> char)
        False -> digits_done(acc, chars)
      }
    _ -> digits_done(acc, chars)
  }
}

fn digits_done(
  acc: String,
  chars: List(String),
) -> Result(#(String, List(String)), Nil) {
  case acc == "" {
    True -> Error(Nil)
    False -> Ok(#(acc, chars))
  }
}

fn optional_fraction(
  chars: List(String),
) -> Result(#(String, List(String)), Nil) {
  case chars {
    [".", ..rest] ->
      case take_digits(rest, "") {
        Error(Nil) -> Error(Nil)
        Ok(#(digits, rest)) -> Ok(#("." <> digits, rest))
      }
    _ -> Ok(#("", chars))
  }
}

fn skip_spaces(chars: List(String)) -> List(String) {
  case chars {
    [" ", ..rest] -> skip_spaces(rest)
    _ -> chars
  }
}

fn one_suffix(chars: List(String)) -> Result(Suffix, Nil) {
  case chars {
    [] -> Ok(Bare)
    ["%", ..rest] -> percent_tail(skip_spaces(rest))
    ["°", " ", letter, ..rest] -> degree(letter, rest)
    ["°", letter, ..rest] -> degree(letter, rest)
    _ -> suffix_word(chars)
  }
}

fn percent_tail(chars: List(String)) -> Result(Suffix, Nil) {
  case chars {
    [] -> Ok(Percent)
    _ ->
      case take_word(chars) {
        Ok(#(word, rest)) ->
          case string.lowercase(word) == "rh" {
            True -> ended(Percent, rest)
            False -> Error(Nil)
          }
        Error(Nil) -> Error(Nil)
      }
  }
}

fn suffix_word(chars: List(String)) -> Result(Suffix, Nil) {
  case chars {
    [char, ..rest] ->
      case char == "µ" || char == "μ" {
        True -> mol_word(rest)
        False -> unit_word(chars)
      }
    _ -> Error(Nil)
  }
}

fn mol_word(chars: List(String)) -> Result(Suffix, Nil) {
  case take_word(chars) {
    Ok(#(word, rest)) ->
      case string.lowercase(word) == "mol" {
        True -> ended(Umol, rest)
        False -> Error(Nil)
      }
    Error(Nil) -> Error(Nil)
  }
}

fn unit_word(chars: List(String)) -> Result(Suffix, Nil) {
  case take_word(chars) {
    Ok(#(word, rest)) -> named_unit(string.lowercase(word), skip_spaces(rest))
    Error(Nil) -> Error(Nil)
  }
}

fn named_unit(word: String, rest: List(String)) -> Result(Suffix, Nil) {
  case word {
    "c" | "celsius" -> ended(DegC, rest)
    "f" | "fahrenheit" -> ended(DegF, rest)
    "kpa" -> ended(Kpa, rest)
    "umol" -> ended(Umol, rest)
    "degree" | "degrees" -> degree_word(rest)
    _ -> Error(Nil)
  }
}

fn degree_word(chars: List(String)) -> Result(Suffix, Nil) {
  case take_word(chars) {
    Ok(#(word, rest)) ->
      case string.lowercase(word) {
        "c" | "celsius" -> ended(DegC, skip_spaces(rest))
        "f" | "fahrenheit" -> ended(DegF, skip_spaces(rest))
        _ -> Error(Nil)
      }
    Error(Nil) -> Error(Nil)
  }
}

fn take_word(chars: List(String)) -> Result(#(String, List(String)), Nil) {
  read_word(chars, "")
}

fn read_word(
  chars: List(String),
  acc: String,
) -> Result(#(String, List(String)), Nil) {
  case chars {
    [char, ..rest] ->
      case ascii_letter(char) {
        True -> read_word(rest, acc <> char)
        False -> word_done(acc, chars)
      }
    _ -> word_done(acc, chars)
  }
}

fn word_done(
  acc: String,
  chars: List(String),
) -> Result(#(String, List(String)), Nil) {
  case acc == "" {
    True -> Error(Nil)
    False -> Ok(#(acc, chars))
  }
}

fn ascii_letter(char: String) -> Bool {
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
    | "A"
    | "B"
    | "C"
    | "D"
    | "E"
    | "F"
    | "G"
    | "H"
    | "I"
    | "J"
    | "K"
    | "L"
    | "M"
    | "N"
    | "O"
    | "P"
    | "Q"
    | "R"
    | "S"
    | "T"
    | "U"
    | "V"
    | "W"
    | "X"
    | "Y"
    | "Z" -> True
    _ -> False
  }
}

fn degree(letter: String, rest: List(String)) -> Result(Suffix, Nil) {
  case string.lowercase(letter) {
    "c" -> ended(DegC, rest)
    "f" -> ended(DegF, rest)
    _ -> Error(Nil)
  }
}

fn ended(suffix: Suffix, rest: List(String)) -> Result(Suffix, Nil) {
  case rest {
    [] -> Ok(suffix)
    _ -> Error(Nil)
  }
}

fn to_float(digits: String) -> Result(Float, Nil) {
  float.parse(digits)
  |> result.or(result.map(int.parse(digits), int.to_float))
}

fn digit(char: String) -> Bool {
  case char {
    "0" | "1" | "2" | "3" | "4" | "5" | "6" | "7" | "8" | "9" -> True
    _ -> False
  }
}

fn has_known(reading: Reading) -> Bool {
  reading.temperature != None
  || reading.humidity_pct != None
  || reading.ppfd != None
  || reading.light != None
  || reading.soil_moisture != None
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
  row.soil_moisture != None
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
    "soil_moisture" -> soil_cell(row)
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

fn soil_cell(row: Reading) -> String {
  case row.soil_moisture {
    Some(SoilPercent(value)) -> format_float(value)
    Some(SoilKpa(text)) -> text
    None -> ""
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
