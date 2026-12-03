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

pub fn any_over_cap_account_never_calls_recommend_test() {
  use account <- qcheck.given(over_cap_accounts())
  let refusal = cap.gate(account, fn() { panic as "recommend was called" })
  assert refusal == cap.CapReached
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
