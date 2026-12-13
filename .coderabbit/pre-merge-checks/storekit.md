---
id: pourstl-storekit
name: PourSTL StoreKit review
mode: warning
report: platform
paths:
  - "PourSTL/Services/Pro*.swift"
  - "PourSTL/Features/Stubs/ProStubs.swift"
  - "PourSTLTests/Pro*.swift"
  - "PourSTL.storekit"
  - "PourSTL.xcodeproj/xcshareddata/xcschemes/*.xcscheme"
  - "project.yml"
  - "scripts/test_ios.sh"
  - ".github/workflows/ci.yml"
---

Review the changed code against `.agents/skills/pourstl-storekit-testing/SKILL.md`.
Pass unrelated changes. For relevant changes, flag a regression with its
file, the failure it can cause and the smallest test that would catch it.

- Entitlements must use verified StoreKit payloads. Check that expired or
  revoked purchases cannot unlock Pro outside a valid grace period.
- Grace-period tests should use typed fixture properties and prove that
  the verified transaction has expired, renewal info is verified, status
  is in grace and the grace deadline is still ahead.
- Check that first sync warms up once without AppStore.sync() in setup,
  subsequent waits are bounded and a timeout fails the test instead of
  being treated as an empty entitlement set.
- Check that both shared schemes use ../../PourSTL.storekit for LaunchAction
  and TestAction, and CI still exercises the full ProEntitlementStoreTests
  group. A code review alone cannot establish that the tests passed.
