//// Cases for `scripts/eval.sh`.
////
//// A case is a stubbed reply and the reply the case expects.
//// The case passes when those two replies are the same string.
//// This module does not call a provider and does not read an API key.

import gleam/int
import gleam/io
import gleam/list
import gleam/string

pub type Case {
  Case(name: String, stubbed_reply: String, expected_reply: String)
}

pub type Grade {
  Passed(String)
  Failed(String)
}

pub fn suite() -> List(Case) {
  [
    Case(
      name: "stubbed-reply",
      stubbed_reply: "ready",
      expected_reply: "not-ready",
    ),
  ]
}

pub fn grade(item: Case) -> Grade {
  case item.stubbed_reply == item.expected_reply {
    True -> Passed(item.name)
    False -> Failed(item.name)
  }
}

pub fn grade_suite(cases: List(Case)) -> List(Grade) {
  list.map(cases, grade)
}

pub fn exit_code(grades: List(Grade)) -> Int {
  case list.any(grades, failed) {
    True -> 1
    False -> 0
  }
}

pub fn report(grades: List(Grade)) -> String {
  let lines = list.map(grades, grade_line)
  string.join(
    list.append(lines, ["eval_exit " <> int.to_string(exit_code(grades))]),
    "\n",
  )
}

pub fn main() -> Nil {
  io.println(report(grade_suite(suite())))
}

fn failed(grade: Grade) -> Bool {
  case grade {
    Passed(_) -> False
    Failed(_) -> True
  }
}

fn grade_line(grade: Grade) -> String {
  case grade {
    Passed(name) -> "eval " <> name <> " passed"
    Failed(name) -> "eval " <> name <> " failed"
  }
}
