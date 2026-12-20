import envoy

pub fn is_unit() -> Bool {
  case envoy.get("GDO_TEST_SUITE") {
    Ok("e2e") -> False
    _ -> True
  }
}

pub fn is_e2e() -> Bool {
  envoy.get("GDO_TEST_SUITE") == Ok("e2e")
}
