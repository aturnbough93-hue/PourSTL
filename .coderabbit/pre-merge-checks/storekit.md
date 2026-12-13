---
id: pourstl-storekit
name: PourSTL StoreKit review
mode: warning
report: platform
paths:
  - "PourSTL/App/PourSTLApp.swift"
  - "PourSTL/Services/Pro*.swift"
  - "PourSTL/Features/Stubs/ProStubs.swift"
  - "PourSTLTests/Pro*.swift"
  - "PourSTL.storekit"
  - "PourSTL.xcodeproj/xcshareddata/xcschemes/*.xcscheme"
  - "project.yml"
  - "scripts/test_ios.sh"
  - ".github/workflows/ci.yml"
---

# StoreKit purchase and restore checks

Review the changed code against `.agents/skills/pourstl-storekit-testing/SKILL.md`.
Pass unrelated changes. For relevant changes, flag a regression with its
file, the failure it can cause and the smallest test that would catch it.

- Check that the app still starts entitlement monitoring at launch.
  Only verified StoreKit payloads may grant access. Revocation always
  ends access. An expired purchase grants access only during a valid
  billing grace period.
- In StoreKit integration tests that assert access during grace, check
  typed fixture properties, an expired verified transaction, verified
  renewal info, in-grace status and a future grace deadline. Snapshot
  unit tests can use synthetic values without a StoreKit session.
- Check that first sync warms up once without AppStore.sync() in setup,
  subsequent waits are bounded and a timeout fails the test instead of
  being treated as an empty entitlement set.
- Check that both shared schemes use ../../PourSTL.storekit for LaunchAction
  and TestAction, and CI still exercises the full ProEntitlementStoreTests
  group. A code review alone cannot establish that the tests passed.
