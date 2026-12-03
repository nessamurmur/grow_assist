import gleam/list
import gleam/string
import gleeunit
import qcheck

import grow_assist/eval

pub fn main() {
  gleeunit.main()
}

pub fn suite_passes_test() {
  let grades = eval.grade_suite(eval.suite())
  assert grades != []
  assert list.any(grades, failed) == False
  assert eval.exit_code(grades) == 0
  assert string.ends_with(eval.report(grades), "eval_exit 0")
}

pub fn mismatched_stub_fails_test() {
  let item =
    eval.Case(
      name: "mismatch",
      stubbed_reply: "ready",
      expected_reply: "not-ready",
    )
  let grades = [eval.grade(item)]
  let assert [eval.Failed(name)] = grades
  assert name == "mismatch"
  assert eval.exit_code(grades) == 1
  assert string.contains(eval.report(grades), "eval mismatch failed")
  assert string.ends_with(eval.report(grades), "eval_exit 1")
}

pub fn exit_code_is_zero_only_when_every_case_passes_test() {
  let name =
    qcheck.string_from(qcheck.lowercase_ascii_codepoint())
    |> qcheck.map(fn(value) { "c" <> value })
  let grade =
    qcheck.tuple2(name, qcheck.bool())
    |> qcheck.map(fn(pair) {
      let #(name, passed) = pair
      case passed {
        True -> eval.Passed(name)
        False -> eval.Failed(name)
      }
    })
  use grades <- qcheck.given(qcheck.list_from(grade))
  let code = eval.exit_code(grades)
  let want = case list.any(grades, failed) {
    True -> 1
    False -> 0
  }
  assert code == want
}

fn failed(grade: eval.Grade) -> Bool {
  case grade {
    eval.Passed(_) -> False
    eval.Failed(_) -> True
  }
}
