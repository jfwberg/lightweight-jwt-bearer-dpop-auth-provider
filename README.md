# Lightweight - JWT Bearer DPoP Auth Provider

A generic JWT Bearer Auth Provider for Salesforce Named Credentials, with optional
DPoP support. It obtains access tokens for outbound API calls from Apex while
Salesforce manages the stored credentials and token renewal.

The supported DPoP resource-call configuration uses **opaque access tokens**.
The JWT Bearer grant still uses a signed JWT assertion to acquire those tokens:
**a JWT assertion and a JWT access token are different things**.

This project targets Apex API integrations. Data Cloud, MCP servers, and other
integrations that require JWT access tokens are outside its supported scope.
The endpoint and assertion claims are configurable for other authorization servers;
live integration testing so far has used Salesforce as the remote server.

## Package information and installation links

| Package detail | Value |
|---|---|
| Package type | Second-generation managed package |
| Namespace | `oauth` |
| Current released version | `0.1.0-2` |
| Provider installation ID | `04tP3000002ME9dIAG` |
| Package ID | `0HoP3000000028HKAQ` |
| Salesforce API version | `68.0` |
| License | [MIT](LICENSE) |

Install the required dependencies in the order below, then install the provider.
Choose the link for your target org. Provider version **0.1.0-2 is released**,
promoted from beta on 27 November 2026. Recorded test evidence and remaining
follow-ups are tracked in [the testing checklist](docs/TESTING.md).

| Package | Version | Production | Sandbox | GitHub |
|---|---|---|---|---|
| Apex Unit Test Util v2 (required) | 2.9.0-1 | [Install](https://login.salesforce.com/packaging/installPackage.apexp?p0=04tP3000002MBWjIAO) | [Install](https://test.salesforce.com/packaging/installPackage.apexp?p0=04tP3000002MBWjIAO) | [Repository](https://github.com/jfwberg/lightweight-apex-unit-test-util-v2) |
| OAuth DPoP Util (required) | 0.1.0-3 | [Install](https://login.salesforce.com/packaging/installPackage.apexp?p0=04tP3000002MBTVIA4) | [Install](https://test.salesforce.com/packaging/installPackage.apexp?p0=04tP3000002MBTVIA4) | [Repository](https://github.com/jfwberg/lightweight-oauth-dpop-util) |
| REST Util (required) | 0.16.0-1 | [Install](https://login.salesforce.com/packaging/installPackage.apexp?p0=04tP3000002MEWDIA4) | [Install](https://test.salesforce.com/packaging/installPackage.apexp?p0=04tP3000002MEWDIA4) | [Repository](https://github.com/jfwberg/lightweight-rest-util) |
| **JWT Bearer DPoP Auth Provider** | **0.1.0-2** | [Install](https://login.salesforce.com/packaging/installPackage.apexp?p0=04tP3000002ME9dIAG) | [Install](https://test.salesforce.com/packaging/installPackage.apexp?p0=04tP3000002ME9dIAG) | [Repository](https://github.com/jfwberg/lightweight-jwt-bearer-dpop-auth-provider) |
| Auth Provider Util v2 (optional) | 0.13.0-1 | [Install](https://login.salesforce.com/packaging/installPackage.apexp?p0=04tP3000002MGGHIA4) | [Install](https://test.salesforce.com/packaging/installPackage.apexp?p0=04tP3000002MGGHIA4) | [Repository](https://github.com/jfwberg/lightweight-auth-provider-util) |
| SOAP Util (optional provisioning) | 0.6.0-1 | [Install](https://login.salesforce.com/packaging/installPackage.apexp?p0=04tP3000002MGbFIAW) | [Install](https://test.salesforce.com/packaging/installPackage.apexp?p0=04tP3000002MGbFIAW) | [Repository](https://github.com/jfwberg/lightweight-soap-util) |

Package installation is followed by permission assignment, credential configuration
and authentication. See [Installation](#installation) for the setup steps and the
scratch-org template. Auth Provider Util uses namespace `lwt` and provides optional
per-user subject mapping and logging/history. SOAP Util supports the Salesforce
provisioning example.

## Components and responsibilities

| Component | Responsibility |
|---|---|
| `oauth.JwtBearerDPoPAuthProvider` | Sign the JWT assertion, call the token endpoint, handle its DPoP nonce challenge, and return the access token to Salesforce. |
| `JwtBearerDPoPAuthProvider__mdt` | Configure endpoint, assertion claims, certificates, principal mode and logging. |
| Salesforce Named / External Credentials | Store the access token, select the principal and initiate renewal. |
| Lightweight - OAuth DPoP Util (`oauth`) | Generate proofs and header formulas; persist nonce state with user/shared isolation. |
| Calling Apex / resource library | Select the resource URL and method, attach Authorization and DPoP headers, and handle resource responses and retries. |
| Optional Lightweight - Auth Provider Util (`lwt`) | Resolve source-user context, map per-user subjects, and provide logging/history. |

The provider contains no resource API execution. The resource scripts demonstrate
how another library can consume the utility APIs. This package does not maintain
its own access-token store or extract tokens through an echo/proxy service.

## Authentication and renewal flow

1. The External Credential invokes the custom Auth Provider. Its initiation method
   returns to the Salesforce Auth Provider callback, carrying the state parameter.
2. In named-principal mode, the provider uses the configured JWT subject. In
   per-user mode, the optional mapping utility resolves the source user and the
   subject configured for that user and Auth Provider.
3. The provider creates an RS256 assertion with `iss`, `sub`, `aud`, a unique `jti`
   and a five-minute `exp`, signed with the configured Salesforce certificate.
4. It POSTs `grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer` and `assertion`
   to the **full configured token endpoint**. No Salesforce path is appended.
5. With DPoP enabled, it adds a fresh proof for that POST, signed with the DPoP
   certificate. Each exchange starts without a cached nonce. A `use_dpop_nonce`
   challenge with a `DPoP-Nonce` header triggers one retry with a new assertion and
   proof containing that nonce. Missing nonce headers and repeated challenges fail.
6. A successful DPoP exchange must return HTTP 200 and `token_type: DPoP`. Any
   supplied nonce is published asynchronously through `oauth.NonceStore`. A nonce
   on the success response replaces the challenge nonce. Servers that do not
   require or supply a nonce can authenticate without creating a nonce record.
7. The provider returns the token to Salesforce, which stores it in the External
   Credential's encrypted token storage.

When Salesforce requests renewal, the provider performs a **new JWT Bearer
exchange**, including the same nonce challenge handling. There is no OAuth
refresh-token grant. The provider uses the framework's refresh-token value to
retain the source-user identity for per-user renewal; it is not a remote refresh token.

With DPoP disabled, the provider omits proofs and nonce publication. The resource
caller must then use the authorization scheme required by that integration rather
than the DPoP-specific example below.

## Resource-call flow

The caller reads the applicable nonce, builds a proof for the exact resource
method and URL, and supplies two separate headers:

```apex
req.setHeader('Authorization', oauth.DPoPProof.authorizationFormula());
req.setHeader('DPoP', oauth.DPoPProof.forNamedCredential(
    method, targetUrl, certificateName, nonce
));
```

At callout execution, Salesforce resolves the stored OAuth token. The formulas
insert it into Authorization, calculate its SHA-256 `ath` hash, and sign the final
DPoP proof. The calling Apex code does not need the plaintext stored token.

The resource proof uses the **same DPoP certificate as token acquisition** and
contains the method, target URI, issue time, unique ID, token hash and optional
nonce. The utility excludes query and fragment from the proof's `htu` claim;
the actual HTTP request still uses its complete URL. Generate a new proof for
every explicit attempt. Ordinary Bearer authorization cannot substitute for
`Authorization: DPoP <token>` when the token is DPoP-bound.

Nonce-store readers and writers must agree on this context:

- Prefix: `jwt-bearer-dpop`.
- Auth Provider name and JWT issuer.
- Token endpoint **origin** (scheme, host and non-default port; no path/query).
- DPoP public-key thumbprint.

Named principal uses a shared entry. Per-user mode writes for the resolved source
user and reads in that user's context. User and shared entries remain separate,
even when the same user authenticates both principals. Nonce retention is a local
policy, not a server-issued expiry. Token-endpoint and resource-server nonce
policies can differ; resource challenge handling belongs to the caller.

See [script 16](scripts/16_Test_DPoP_Resource.apex) for context construction and a
single explicit resource nonce retry. Allow asynchronous nonce publication to
complete before testing in another transaction.

## Confirmed limitation: JWT access tokens are truncated

**Use opaque access tokens with this Named Credential formula path.** JWT access
token issuance succeeds, but issuance does not prove that the token can be sent
intact to a resource endpoint.

Salesforce documents a maximum of **1,300 displayed characters after evaluation
of a custom-header formula expression**, which can truncate access tokens. This
is a formula/merge limitation, not a general HTTP header limit or an Apex String
limit. See [Named Credential formula functions and limits](https://help.salesforce.com/s/articleView?id=sf.nc_named_creds_formula_functions.htm&language=en_US&type=5).

Our captured JWT test established the following:

| Observation | Result |
|---|---|
| Token exchange | HTTP 200 with `token_type: DPoP`; JWT token length 1,531 characters. |
| Received Authorization | `DPoP ` plus exactly 1,300 token characters: 1,305 characters total. |
| Received token signature | Only 111 Base64url characters; the JWT signature was incomplete. |
| Received DPoP proof | 1,200 characters; its RSA signature verified using its embedded public key. |
| Token hash comparison | The proof's `ath` did not match the truncated token received by the endpoint. |
| Resource result | HTTP 401 `INVALID_AUTH_HEADER`; switching to opaque tokens and reauthenticating restored successful calls. |

The five-character `DPoP ` prefix was outside the truncated token substitution in
that capture. Budget each evaluated expression and inspect actual wire results;
do not assume a fixed 1,300-character ceiling for the entire concatenated header.

The DPoP header has a **separate size budget**. Its `ath` is always 43 Base64url
characters, regardless of whether the token is opaque or JWT. The complete token
is not embedded in that proof. Changing token format alone therefore does not
increase the proof size. Certificate key size, URI, nonce and other proof claims do.

Use a **2048-bit RSA DPoP certificate** for the tested formula implementation.
A 4096-bit public JWK and signature can exceed the formula budget and produce
`DPOP_FORMULA_TOO_LARGE`. The JWT assertion can use a separate, larger certificate.
The measured 1,200-character proof leaves only about 100 characters of headroom;
a longer resource URI or nonce can still exceed the limit with a 2048-bit key.

Splitting a token across formulas does not solve a direct resource call: Apex has
no supported API to read the Named Credential's encrypted stored token, and the
server requires one complete Authorization header. Recombining chunks through
a final oversized formula encounters the same limitation. Apex `FormulaEval`
does not offer the Named Credential `$Credential` global. A proxy/echo round trip
would introduce another token-handling component and is not part of this design.

Apex could send a full header if it acquired a token directly, but without retaining
that token between independent transactions it would need additional exchanges.
We deliberately retain Salesforce-managed token storage and renewal instead.
No separate access-token persistence, token-extraction service, or long-JWT
workaround is implemented.

Earlier apparent JWT resource success is **unconfirmed**: the stored token format
was not independently established during that run, and a previously cached opaque
token could explain it. See [TESTING.md](docs/TESTING.md) for evidence and pending checks.

## Other flow limitations

- Only the JWT Bearer grant is implemented. Assertions use RS256 and a five-minute
  lifetime. The request contains `grant_type` and `assertion`; servers requiring
  additional token parameters such as `scope` or a client secret need an extension.
- Named Credential renewal can occur inside `Http.send()`, after the resource proof
  has been constructed. The caller may then hold an older nonce, and a platform
  retry can reuse the fixed proof ID/time. Token renewal succeeding is not proof
  that the retried resource request is valid. Script 16 diagnoses `INVALID_SESSION_ID`;
  rerun in a new transaction after nonce-event delivery when investigating this case.
  General renewal recovery belongs in the calling library.
- Reauthenticate after changing the token format or DPoP certificate. Changing
  an ECA setting does not establish that the existing stored token was replaced.
- The generic endpoint/claims configuration does not establish interoperability
  with every authorization server. Salesforce is the tested remote-server example.

## Installation

### Prerequisites

Use a Salesforce org that supports API version **68.0**, Salesforce CLI, and an
account able to deploy Apex/metadata, install packages and configure credentials.
For a scratch org, authorize a Dev Hub and ensure it is associated with the `oauth`
namespace used by this project's scratch-org development configuration.

This repository is the new provider/schema, not an in-place rename of the old
Salesforce-specific managed package. Use a fresh scratch org for development.
The released provider version is `0.1.0-2`; use the installation links above.
The source project retains `0.1.0.NEXT` for subsequent package builds.

### 1. Run the current scratch-org installation template

The current `scripts/01_full_test_install.bat` is a complete development
installation template. It creates and selects a scratch org, installs dependencies
and the pinned provider release, assigns its listed permissions, installs SOAP Util,
runs provisioning and opens the org. Run it from the **scripts directory**:

```powershell
Set-Location scripts
.\01_full_test_install.bat
```

Review its fixed org alias, Dev Hub/default CLI configuration and package IDs before
running. It currently installs provider release `0.1.0-2` (`04tP3000002ME9dIAG`).
For future versions, update that pinned ID before using the template to
acceptance-test the new artifact. The script does not
accept a target-org or `with-util` argument; it uses the default org it selects.
It also does not stop after every failed command, so inspect each installation and
provisioning result. Return to the repository root for the other commands below.

The optional Auth Provider Util and SOAP provisioning are included in this development
workflow. For a minimal integration install, install only the required packages,
configure credentials manually, and keep optional mapping/logging features disabled
if their utility is absent. Source deployment is an alternative developer workflow;
it is not required after installing the provider package.

Install in the order listed in the [package table](#package-information-and-installation-links): REST Util depends on OAuth DPoP Util. The provider
and DPoP utility use `oauth` in separate managed packages. The optional Auth Provider
Util remains in `lwt`. Grant the runtime user the appropriate nonce read/write
permissions for its shared or per-user scope; resource-response persistence in
REST Util requires write permission as well as read permission. Admin permissions
are for setup/administration rather than a substitute for scoped runtime grants.

REST Util 0.16 can publish returned resource nonces asynchronously. Script 24
demonstrates its nonce context and retention configuration. The owner confirmed
acceptance testing with this dependency on 27 November 2026 and subsequently
confirmed promotion of provider version `0.1.0-2` to released status.
The OAuth DPoP Util **post-install handler initializes nonce storage and schedules
cleanup automatically**. Script 18 is a manual recovery/diagnostic tool, not a
normal installation step. If authentication reports `NONCE_SETUP_REQUIRED(oauth)`,
verify that the installed utility version was built with its post-install handler
registered; including the handler class alone is insufficient.

### 2. Provision certificates, remote app and credentials

For a generic remote server, configure the following manually:

1. Create the assertion-signing certificate in Certificate and Key Management and
   register its public certificate with the remote authorization server/client.
2. Create a 2048-bit RSA DPoP certificate. The assertion and DPoP certificates can
   differ. Keep private keys in Salesforce and use certificate unique names in configuration.
3. Configure the remote client for JWT Bearer, appropriate scopes/preauthorization,
   **opaque access tokens**, and DPoP when enabled. Permit the token endpoint through
   the required Salesforce callout access configuration, such as a Remote Site Setting.
4. Create the custom metadata record described below and a custom Auth Provider
   using `JwtBearerDPoPAuthProvider`, linked to that configuration record.
5. Create the OAuth External Credential with that Auth Provider and the required
   named/per-user principal. Grant the intended users principal access through a
   permission set.
6. Create a Named Credential pointing at the **resource base URL**, linked to the
   External Credential. This URL is distinct from the full token endpoint setting.

For the Salesforce-to-Salesforce scratch-org example, the SOAP provisioning script
creates the certificates, remote-site setting, ECA/policies, custom configuration,
Auth Provider, External/Named Credentials and principal permissions. It uses the
current org as the target. Install its additional SOAP utility dependency first:

```powershell
sf package install --package 04tP3000002MGbFIAW --wait 30 --security-type AllUsers --target-org jwt-dpop-test
```

Review [script 13](scripts/13_SOAP_AUTOMATION.apex) before execution. Set `appName`
and `appLabel` for the new integration. The current script sets
`isNamedUserJwtEnabled` to `true`: **change that value to `false` before running**
to request opaque access tokens. Inspect its scope/policy choices. It is a scratch/sandbox provisioning example, not a
production installer. Its final step emails connection details to the running
user; adjust that step if it is not wanted. Avoid rerunning blindly over existing
certificates and credentials.

```powershell
sf apex run --file scripts/13_SOAP_AUTOMATION.apex --target-org jwt-dpop-test
```

Inspect the per-step metadata results: the example catches and logs individual
errors, so a completed anonymous execution alone does not prove every component
was provisioned. The example sets explicit Salesforce audience/issuer/subject,
the full `/services/oauth2/token` endpoint, and a local nonce TTL of 82800 seconds
(the previously tested 23-hour policy).

### 3. Configure the provider

The custom metadata type is `JwtBearerDPoPAuthProvider__mdt` (with `oauth__` prefixes
in installed namespaced metadata). The configuration record name must match the
Auth Provider name/URL suffix. For example, its custom metadata full name has the
form `JwtBearerDPoPAuthProvider.Home_Org`, with the appropriate namespace when required.

| Field | Configuration |
|---|---|
| `Auth_Provider_Name__c` | Auth Provider URL suffix; matches the configuration record name. |
| `Token_Endpoint_URL__c` | Full HTTPS token URL, including path. Its trailing slash and query are preserved in the request. |
| `JWT_Audience__c` | Exact remote-server `aud` value; not inferred from the endpoint. |
| `JWT_Issuer__c` | Exact `iss` value, usually the OAuth client identifier. |
| `JWT_Subject__c` | Named-principal `sub`; required unless per-user mode supplies a mapped subject. |
| `JWT_Signing_Certificate_Name__c` | Unique name of the Salesforce assertion-signing certificate. |
| `Enable_DPoP__c` | Enable DPoP token acquisition; defaults to false. |
| `DPoP_Certificate_Name__c` | Unique name of the DPoP certificate; required when DPoP is enabled. |
| `DPoP_Nonce_TTL_Seconds__c` | Local retention from 1 to 86400 seconds; default/fallback 300. |
| `Enable_Per_User_Mode__c` | Enable source-user resolution and subject mapping through the optional utility. |
| `Enable_Error_Logging__c` | Enable error logging through the optional utility. |
| `Enable_Login_History__c` | Enable login history through the optional utility. |
| `Enable_Per_User_Login_Logging__c` | Enable mapping login-detail updates in per-user mode. |

For Salesforce as the remote server, the example uses the org My Domain URL plus
`/services/oauth2/token`; its audience is explicitly `https://test.salesforce.com`
or `https://login.salesforce.com` as appropriate. The issuer is the client/consumer
key and the subject is the target username. Other servers can use different values.

### 4. Authenticate and configure resource headers

For DPoP resource callouts, set these Named Credential options:

- **Generate Authorization Header: off**, so a generated Bearer header does not
  replace the explicit DPoP Authorization header.
- **Allow Formulas / Merge Fields in HTTP Header: on**, so the token/hash/signature
  formulas are evaluated.
- Configure principal access and authenticate the intended External Credential
  principal from Setup/user settings. Initial authentication is still required
  after provisioning the metadata.

For per-user mode, install the optional utility, create a subject mapping for each
source user and Auth Provider, and authenticate as that user. If a user can access
both named and per-user principals on the same External Credential, check their
sequence numbers: the first applicable principal determines which is selected.
See the [Auth Provider Util setup](https://github.com/jfwberg/lightweight-auth-provider-util).

The optional utility's logging events may also require the
`Lightweight_Auth_Provider_Util_AutoProc` permission set for Automated Process.
Follow that utility's instructions when using its logging features; this is
separate from the OAuth nonce package's post-install initialization.

### 5. Test a real API call

Before running script 16, update its integration identifiers and endpoint settings.
The file may still contain values from a recent echo probe:

- Set `configurationName` to the custom metadata record name.
- Set `namedCredentialName` to the actual API name, including `oauth__` when present.
- Point the Named Credential at the resource server rather than the echo service.
- For the Salesforce example, set `resourcePath` to `/services/data/v68.0/limits`
  and `method` to `GET`.

Authenticate, allow nonce-event delivery to complete, then execute:

```powershell
sf apex run --file scripts/16_Test_DPoP_Resource.apex --target-org jwt-dpop-test
```

A successful resource test returns HTTP 200. Repeat with the intended named/per-user
principal, and exercise renewal. Use [TESTING.md](docs/TESTING.md) to distinguish recorded
results from remaining robustness and interoperability tests.

## Simple callout example

[22_Simple_DPoP_Callout.apex](scripts/22_Simple_DPoP_Callout.apex) uses the existing
configuration and credentials; it creates no metadata. Change the two integration
names and resource path, then run it as the intended principal's user:

```powershell
sf apex run --file scripts/22_Simple_DPoP_Callout.apex --target-org jwt-dpop-test
```

Its `void validateConfiguration(...)` helper contains the configuration assertions
and reads the optional stored nonce. The remaining code builds the two DPoP headers
and makes one GET request. It logs only the status, without a token probe or response
body. Validation cannot inspect the encrypted stored token or prove its format,
length or validity. Use opaque tokens and authenticate before running. For nonce
challenge handling and renewal diagnostics, use script 16 instead.

## Diagnostic scripts

| Script | Purpose |
|---|---|
| `14_Test_Header_Variables.apex` | Formula/proof probe against a controlled echo endpoint; do not log or publish returned credentials. |
| `15_Test_DPoP.apex` | Inspect/verify a supplied proof fixture. |
| `16_Test_DPoP_Resource.apex` | Real Named Credential resource request with a stored nonce and explicit DPoP headers. |
| `17_Test_DPoP_Nonce.apex` | Probe nonce issuance without a JWT assertion; server behaviour varies. |
| `18_Initialize_Nonce_Store.apex` | Manual recovery/diagnostics only; normal installation uses the utility post-install handler. |
| `19_Test_Token_Nonce_Publication.apex` | Exercise a new token exchange and any nonce publication; does not replace the Named Credential's stored token. |
| `24_REST_Util_DPoP_Callout.apex` | REST Util callout with configured nonce read/write scope and asynchronous returned-nonce publication. |
| `21_Test_JWT_Access_Token.apex` | JWT issuance/size diagnostics only; not a supported JWT resource-call configuration. |

Temporary provider token-response, nonce/header and token-size debug statements
have been removed. Never print full token responses or echo responses containing
Authorization values. Successful JWT issuance is not a resource-call compatibility test.

## Package builds and release validation

**Always build package versions with `--code-coverage`.** Do not skip validation.
For example, from the repository root:

```powershell
sf package version create --package "Lightweight - JWT Bearer DPoP Auth Provider" --target-dev-hub YOUR_DEV_HUB --code-coverage --installation-key-bypass --wait 30
```

Build a new beta for dependency changes; installing a newer REST Util in a test org
does not update an existing provider beta's declared dependencies. Install the new
beta into a fresh org, verify its global plugin is available, authenticate with
opaque tokens and exercise the REST Util callout and nonce persistence. Check
asynchronous persistence in a subsequent transaction after event delivery.
Record the package-version coverage result and successful acceptance test before
promotion. Salesforce requires at least 75% package Apex coverage for promotion.

`scripts/02_package_create_managed.bat` is the owner's command template, containing
separate create, delete and promote operations. It is intentionally retained as-is;
select the intended commands rather than treating it as a sequential installer.
## References and project information

- [Salesforce DPoP implementation guide](https://help.salesforce.com/s/articleView?id=xcloud.remoteaccess_dpop_guide.htm&type=5)
- [Named Credential formula functions and limits](https://help.salesforce.com/s/articleView?id=sf.nc_named_creds_formula_functions.htm&language=en_US&type=5)
- [Named Credential architecture and protected token storage](https://developer.salesforce.com/docs/platform/named-credentials/references/named-credentials-reference/nc-glossary.html)
- [FormulaEval supported globals](https://developer.salesforce.com/docs/platform/apex-ref/references/apex-ref/apex-enum-formulaeval-formulaglobal.html)
- [External Client App global OAuth metadata](https://developer.salesforce.com/docs/platform/api-metadata/references/meta-types/metadata-extlclntappglobaloauthsettings.html)
- [Lightweight - OAuth DPoP Util](https://github.com/jfwberg/lightweight-oauth-dpop-util)
- [Lightweight - Auth Provider Util](https://github.com/jfwberg/lightweight-auth-provider-util)
- [Lightweight - REST Util](https://github.com/jfwberg/lightweight-rest-util)
- [Lightweight - Apex Unit Test Util v2](https://github.com/jfwberg/lightweight-apex-unit-test-util-v2)

Licensed under [MIT](LICENSE). Validate the configuration with your security and
implementation teams before production use. The author's views and solutions are
personal and do not represent Salesforce recommendations.
