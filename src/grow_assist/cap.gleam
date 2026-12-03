//// Refuse the operator test account before the model runs.
////
//// The only fixture is `over-cap`. It is always over its usage cap, so the
//// page can show the refusal. `gate` never runs its callback. Request
//// counting and operator-paid calls are not built.

import gleam/string
import shared/cap as wire

pub const unknown_account = "That account is not a test account."

pub type Account {
  Account(id: String, requests_used: Int, request_cap: Int)
}

pub type Refusal {
  CapReached
}

pub fn lookup(account_id: String) -> Result(Account, Nil) {
  case string.trim(account_id) {
    id if id == wire.over_cap_id ->
      Ok(Account(id: id, requests_used: 1, request_cap: 1))
    _ -> Error(Nil)
  }
}

/// The callback is not run. An account at or over its cap is refused, and
/// there is no operator-paid call for an account under that cap either.
pub fn gate(account: Account, _call: fn() -> a) -> Refusal {
  case account.requests_used >= account.request_cap {
    True -> CapReached
    False -> CapReached
  }
}

pub fn refusal_message(refusal: Refusal) -> String {
  let CapReached = refusal
  wire.cap_reached
}
