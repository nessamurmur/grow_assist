import gleam/string
import gleeunit
import qcheck

import grow_assist/cap
import shared/cap as wire

pub fn main() {
  gleeunit.main()
}

pub fn over_cap_fixture_starts_at_its_request_cap_test() {
  let assert Ok(account) = cap.lookup(wire.over_cap_id)
  assert account.requests_used == 1
  assert account.request_cap == 1
  assert account.requests_used >= account.request_cap
}

pub fn under_cap_account_calls_with_the_operator_key_test() {
  let assert Ok(account) = cap.lookup("under-cap")
  let assert Ok(key) = cap.gate(account, Ok("operator-key"), fn(key) { key })
  assert key == "operator-key"
  assert account.requests_used == 0
  assert account.request_cap == 1
}

pub fn under_cap_account_without_an_operator_key_does_not_call_test() {
  let assert Ok(account) = cap.lookup("under-cap")
  let assert Error(cap.OperatorKeyMissing) =
    cap.gate(account, Error(Nil), fn(_) { panic as "recommend was called" })
  assert string.contains(
    cap.refusal_message(cap.OperatorKeyMissing),
    "operator key",
  )
}

pub fn any_over_cap_account_never_calls_recommend_test() {
  use account <- qcheck.given(over_cap_accounts())
  let assert Error(cap.CapReached) =
    cap.gate(account, Ok("operator-key"), fn(_) {
      panic as "recommend was called"
    })
  assert string.contains(
    cap.refusal_message(cap.CapReached),
    "reached its usage cap",
  )
}

fn over_cap_accounts() -> qcheck.Generator(cap.Account) {
  qcheck.tuple2(qcheck.bounded_int(0, 30), qcheck.bounded_int(0, 30))
  |> qcheck.map(fn(pair) {
    let #(limit, extra) = pair
    cap.Account(
      id: "generated",
      requests_used: limit + extra,
      request_cap: limit,
    )
  })
}
