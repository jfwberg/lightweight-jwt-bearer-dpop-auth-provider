# DPoP integration test checklist

Updated: 27 November 2026.

## Current acceptance evidence and next beta

- [x] Owner confirmed acceptance testing works with REST Util 0.16 on 27 November
  2026, including the new resource nonce functionality. This records owner-reported
  acceptance, not a new automated test run or independently captured storage trace.
- [x] Temporary provider response-body, nonce/authentication-header and token-size
  debug statements removed for the next build.
- [ ] Build the next provider beta with the updated declared dependencies:
  Apex Unit Test Util 2.9.0-1, OAuth DPoP Util 0.1.0-3, REST Util 0.16.0-1.
- [ ] Install and acceptance-test that exact new beta, including global plugin
  visibility, authentication, renewal and asynchronous resource nonce persistence.
- [ ] Capture the package build's coverage result. All future version builds must
  use `--code-coverage`; do not skip validation. Promotion requires at least 75%.

The historical pending items below remain where no separate result was recorded;
they must not be read as undoing the owner-confirmed working integration above.
## OAuth namespace migration - detailed evidence

The provider now uses `oauth`, shared with the separate DPoP utility package.
Older `lwt` references below describe historical execution evidence, not the current
provider namespace. The optional `lwt.AuthProviderUtil` is an external dependency
and deliberately retains its original namespace.

- [ ] Create a fresh scratch org using the `oauth` namespace and install dependencies.
- [ ] Compile and run `JwtBearerDPoPAuthProviderTest` in that org.
- [ ] Provision and authenticate credentials using the updated `oauth__` references.
- [ ] Verify optional per-user mapping and logging across the `oauth` / `lwt` boundary.
- [ ] Repeat opaque-token DPoP resource calls and renewal.

## Generic-provider refactor — fresh-org verification pending

The provider is now `JwtBearerDPoPAuthProvider`, configured through
`JwtBearerDPoPAuthProvider__mdt`. The checked historical results below belong to
the previous Salesforce-specific implementation. The latest owner-confirmed acceptance is recorded above. Historical automated
results do not establish coverage or installed-artifact validation for the next beta.

- [x] Offline checks passed: project JSON, metadata XML parsing, renamed source/field
  references, and Salesforce CLI source-to-metadata conversion. These checks do not
  compile Apex or execute its tests.
- [ ] Deploy renamed metadata, class and permission set to a new scratch org.
- [ ] Run `JwtBearerDPoPAuthProviderTest`, including custom endpoint/audience,
  nonce-optional success, and configurable nonce retention checks.
- [ ] Run SOAP provisioning with the full token endpoint, explicit JWT claims,
  and the Salesforce example nonce retention of 82800 seconds.
- [ ] Repeat initial authentication and JWT Bearer renewal, with DPoP on and off.
- [ ] Repeat named-principal and per-user authentication and nonce-store reads.
- [ ] Record the new beta's opaque-token resource result; JWT access tokens remain
  outside the supported resource configuration due to the merge-value limit.
- [ ] Exercise a non-Salesforce authorization server before claiming live compatibility.

## Historical Salesforce baseline

The functional checks below are complete for the configurations tested during
development. Evidence distinguishes captured execution results from live tests
reported by the repository owner. A checked item does not imply every token
format/principal-mode combination has been tested.

## Authentication and token renewal

- [x] JWT bearer remains the only grant implemented by the Auth Provider.
- [x] Initial authentication obtains a DPoP-bound access token.
- [x] Token endpoint returns `400 / use_dpop_nonce` and `DPoP-Nonce`;
  the provider retries and receives `200` with `token_type: DPoP`.
  Evidence: captured token response logs on 24 November.
- [x] Named-principal authentication works.
- [x] Per-user browser authentication works with the existing source-user
  resolution and mapping mechanism. Evidence: owner-confirmed live test.
- [x] Renewal works through a fresh JWT bearer exchange, preserving the
  source-user identity convention; no OAuth refresh-token grant was introduced.
  Evidence: owner-confirmed live test and captured direct renewal execution.

## Nonce storage and managed-package integration

- [x] Successful token acquisition publishes a nonce asynchronously.
- [x] The resource caller reads the persisted nonce without a hardcoded value.
- [x] User and shared entries remain separate, including when the same source
  user performs both authentication modes. Owner confirmed both modes working.
- [x] Auth Provider source in namespace `lwt` successfully consumes the installed
  utility's `oauth.*` public APIs in the fresh scratch-org setup.
- [x] Installed nonce storage is initialized and usable after resolving the
  missing post-install-handler configuration encountered during packaging.
  Follow-up authentication and resource calls succeeded.
- [x] Public-key identity is derived from the Salesforce certificate; resource
  generation requires no manually exported JWK.

## Resource calls and access-token formats

- [x] Opaque access token: authenticate and call
  `GET /services/data/v68.0/limits` successfully with DPoP.
  Evidence: captured HTTP 200 results, including Home_Org6 on 25 November.
- [x] JWT access token: token acquisition succeeds with the ECA configured to
  issue JWT-based access tokens. Evidence: owner-confirmed Home_Org7 test.
- [ ] UNCONFIRMED: JWT access token resource calls through the Named Credential.
  The earlier successful call did not independently establish the stored token format;
  a previously cached opaque token is a possible explanation. On 25 November,
  Home_Org10 issued a 1531-character JWT, then the resource call returned HTTP 401
  INVALID_AUTH_HEADER. The owner confirmed success after switching to opaque tokens.
- [x] Named Credential formulas hash the actual stored access token into `ath`.
  Evidence: independently matched token hash and successful resource calls.
- [x] Certificate-backed proof signing is valid. Evidence: successful Apex
  signature verification and Salesforce accepting the resource proofs.
- [x] Automatic Authorization-header generation is disabled while header
  formulas remain enabled. Home_Org6 initially returned `INVALID_SESSION_ID`;
  disabling automatic generation produced HTTP 200. Step 14 of the automation
  now sets `generateAuthorizationHeader` to `false`; script 16 checks it first.

Opaque resource calls are verified. JWT issuance is verified, but JWT resource
compatibility is unconfirmed. Neither JWT resource success nor a full token-format/
principal-mode matrix can be inferred from the earlier results.

## Provisioning and repeatability

- [x] SOAP automation provisions the integration end to end in a fresh scratch
  org. Evidence: owner-confirmed inbound/outbound setup and subsequent calls.
- [x] Custom Auth Provider configuration metadata is created through the
  automation, using the generated app/consumer-key/certificate/org details.
- [x] Provisioning can select JWT versus opaque access-token issuance.
- [x] Managed-package consumer references and dependency setup use `oauth`,
  not the former local utility source or the proposed `oauth2` namespace.

## Confirmed limits and setup discoveries

- [x] Reproduced `DPOP_FORMULA_TOO_LARGE` with the larger DPoP certificate.
- [x] A 2048-bit DPoP certificate resolves the size failure in the tested setup.
  Keep the separate JWT assertion-signing certificate configurable. URI/nonce
  growth can still exceed the formula budget; 2048 bits is not a universal fit.
- [ ] UNCONFIRMED: a JWT token fits the real Named Credential request path.
  Current captured JWT length is 1531 characters (1536 with the DPoP prefix),
  exceeding the 1300-character formula evaluation limit. The resulting resource
  failure and opaque-token success support truncation as the cause; on-wire
  header length/hash comparison has not yet been performed.
- [x] Recorded the JWT ECA scope prerequisites discovered during testing:
  excessive scopes caused `too many scopes requested`; removing `refresh_token`
  caused an error requiring that scope and an installed/preauthorized app.
  The owner adjusted the configuration and JWT authentication then succeeded.
  This scope requirement does not change the provider's JWT bearer renewal grant.
- [x] Post-install initialization requires registering `DPoPNonceInstall` when
  building the utility package version; merely including the class is insufficient.
  Missing registration was diagnosed from `NONCE_SETUP_REQUIRED` and corrected
  during the owner's packaging work.

## Automated regression evidence

- [x] Last combined recorded run passed all **30 tests**: 14 nonce-store tests,
  4 proof-utility tests, and 12 Auth Provider tests, with deployment coverage
  checks satisfied. Deployment: `0AfTA00000T3taM0AR`, 24 November 2026.
- [x] Automated coverage includes user/delegated/shared isolation, permissions,
  event batches, expiry, ordering/invalidation, tampering, Base64url/token hashing,
  proof/formula bounds, URI handling, and nonce-challenge detection.
- [x] Subsequent fresh-org managed integration was exercised live as recorded above.

The 30-test result is the recorded pre-extraction combined source run, not a claim
that all utility test classes are deployed or rerun from this consumer repository.
The utility's own tests now belong to its separate project.

## Separate robustness and release follow-ups

These are not completed by the functional successes above:

- [ ] Live recovery after deleting or expiring a stored nonce.
- [ ] Deterministic recovery when token renewal races asynchronous nonce visibility.
  The Home_Org6 failure was traced to header generation, not proof of this race.
- [ ] Live two-distinct-user isolation test, beyond automated isolation coverage.
- [ ] Negative resource tests: missing proof, wrong certificate, and replayed proof.
- [ ] Fresh-install assertion that setup and cleanup scheduling occur without any
  manual initialization, plus managed upgrade behaviour.
- [ ] Concurrent load, storage capacity, exhausted event retries, and sandbox-refresh
  behaviour under the standalone managed package.

No test rerun was performed merely to update this checklist. This document records
the execution evidence and owner confirmations from the implementation session.
