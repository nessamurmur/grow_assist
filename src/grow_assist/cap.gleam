//// Decide whether an operator test account may call the model.
////
//// The grower's pasted key is not capped. A named test account is charged to
//// the operator. `gate` calls the model only when the account is under its
//// request cap and `GROW_ASSIST_OPERATOR_KEY` is set. The key passed to that
//// call is the operator key.

import gleam/string
import shared/cap as wire

const under_cap_id = "under-cap"

const operator_key_missing = "The operator key is not configured."

pub const unknown_account = "That account is not a test account."

pub type Account {
  Account(id: String, requests_used: Int, request_cap: Int)
}

pub type Refusal {
  CapReached
  OperatorKeyMissing
}

pub fn lookup(account_id: String) -> Result(Account, Nil) {
  case string.trim(account_id) {
    id if id == wire.over_cap_id ->
      Ok(Account(id: id, requests_used: 1, request_cap: 1))
    id if id == under_cap_id ->
      Ok(Account(id: id, requests_used: 0, request_cap: 1))
    _ -> Error(Nil)
  }
}

/// Run `call` only when the account is under its request cap and the operator
/// key is set. The string passed to `call` is that operator key.
pub fn gate(
  account: Account,
  operator_key: Result(String, Nil),
  call: fn(String) -> a,
) -> Result(a, Refusal) {
  case reached_request_cap(account) {
    True -> Error(CapReached)
    False ->
      case operator_key {
        Error(Nil) -> Error(OperatorKeyMissing)
        Ok(key) ->
          case string.trim(key) {
            "" -> Error(OperatorKeyMissing)
            key -> Ok(call(key))
          }
      }
  }
}

pub fn refusal_message(refusal: Refusal) -> String {
  case refusal {
    CapReached -> wire.cap_reached
    OperatorKeyMissing -> operator_key_missing
  }
}

fn reached_request_cap(account: Account) -> Bool {
  account.requests_used >= account.request_cap
}
