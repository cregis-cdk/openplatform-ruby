<p align="center">English | <a href="./README.md">简体中文</a></p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/cregis-cdk/.github/main/assets/logo-horizontal-white.svg">
    <img src="https://raw.githubusercontent.com/cregis-cdk/.github/main/assets/logo-horizontal.svg" width="320" alt="Cregis CDK">
  </picture>
</p>

<p align="center">
  <a href="https://cregis-cdk.github.io">Website</a> ·
  <a href="https://github.com/cregis-cdk">GitHub Organization</a> ·
  <a href="https://github.com/cregis-cdk/openplatform-ruby">Ruby SDK</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="License: MIT">
  <img src="https://img.shields.io/badge/ruby-%3E%3D%202.6-CC342D.svg" alt="Ruby >= 2.6">
  <img src="https://img.shields.io/badge/gem-cregis--cdk--openplatform-CC342D.svg" alt="Gem: cregis-cdk-openplatform">
</p>

# Cregis OpenPlatform Ruby SDK

**Current version: 0.1.0** · Gem: `cregis-cdk-openplatform` · Module: `CregisCdk::OpenPlatform`

---

## Introduction

The official server-side Ruby SDK for the Cregis custody open platform, covering **OAuth authorization, Treasury Units, address management, merchant / user / Board, coins / fund controls / whitelist, payout & pooling, task approval, transaction record queries, and callback signature verification** — 26 third-party business APIs in total, plus the callback verifier `on_callback` and the configuration query `config`.

**Key features**

- **Zero runtime dependencies**: uses only the Ruby standard library (`net/http`, `json`, `digest`, `openssl`, `securerandom`)
- Supports **Ruby >= 2.6**
- Automatic signing: Basic (OAuth authorization, merchant registration) and Resource (all other business APIs, including `authorizationId`)
- Signature serialization (recursive key sorting, JS number formatting, `nil` handling) is consistent with the Node / Java SDKs and the gateway verification logic
- Unified error model `SDKError`: preserves gateway / custody business code `api_code`, `trace_id`, constant name `api_constant`, category, and whether it is retryable
- Callback verification: HMAC-SHA256 + `X-App-Id` check + `X-Timestamp` replay window
- Injectable custom HTTP Transport, convenient for offline testing / proxies
- Responses are string-keyed Hash / Array; no typed model classes are introduced

---

## Access Modes & Vault Environment

The open platform supports three access modes. **The vault runtime environment (TEE) is determined by the creation method and the authorizing entity**:

| Access Mode | Identity Relationship | Authorization & Calls | Who Determines the Vault Environment |
| --- | --- | --- | --- |
| 1. Target enterprise authorizes the developer to act on its behalf | The developer has no Custody enterprise identity; the target enterprise does | The target enterprise completes authorization on the authorization page; the developer uses `authorizationId` to create treasury units, initiate payouts, etc. on behalf of the target enterprise | The target enterprise (its enterprise environment in Custody) |
| 2. Developer's own enterprise, creating treasury units for target customers to use | The developer has a Custody enterprise identity; target customers do not need one | The developer's enterprise authorizes its own app, then creates treasury units for target customers to use directly | The developer's enterprise (a DEDICATED enterprise uses an independent TEE) |
| 3. Developer's own enterprise, creating enterprises on behalf of target customers | The developer has a Custody enterprise identity; customer enterprises are created by the platform on their behalf | The host enterprise (the developer's own enterprise) authorizes first, then calls `registerMerchant` to create customer enterprises, vaults, and projects on their behalf | The host enterprise's authorization determines the sharing scope (see below) |

**Vault runtime environment (TEE) notes**

- Enterprises created **directly through the Custody platform** are **DEDICATED enterprises** with an independent TEE environment.
- Enterprises created through the **third-party platform API** (`merchant/register`) are all of the **SHARED shared TEE type**, with two sharing modes:
  - **Public security domain**: when no independent DEDICATED enterprise provides a TEE environment, the enterprise shares the platform's public TEE security environment.
  - **Private security domain**: when the business service provider (developer) has registered a DEDICATED enterprise in Custody, the enterprises it creates on behalf of merchants share that independent TEE (private security domain).
- In mode 3, the environment of hosted enterprises is determined automatically by the host enterprise authorization — no environment parameters are needed.
- Corresponding SDK methods: authorization `client.get_authorization_url(...)`; creating an enterprise on behalf of a customer in mode 3 `client.register_merchant(request, authorization_id)`.

---

## Table of Contents

- [Introduction](#introduction)
- [Access Modes & Vault Environment](#access-modes--vault-environment)
- [Requirements](#requirements)
- [Installation](#installation)
- [Quick Start](#quick-start)
- [Configuration](#configuration)
- [Authentication & Signing](#authentication--signing)
- [API Reference](#api-reference)
  - [OAuth Authorization](#oauth-authorization)
  - [Treasury Unit](#treasury-unit)
  - [Address Management](#address-management)
  - [Merchant / User / Board](#merchant--user--board)
  - [Coins / Fund Controls / Whitelist](#coins--fund-controls--whitelist)
  - [Payout & Pooling](#payout--pooling)
  - [Task Approval](#task-approval)
  - [Transaction Records](#transaction-records)
  - [Callback Handling](#callback-handling)
- [Callback Signature Verification](#callback-signature-verification)
- [Error Handling](#error-handling)
- [Environment URLs](#environment-urls)
- [Related Links](#related-links)
- [License](#license)

---

## Requirements

| Item | Requirement |
|----|------|
| Ruby | >= 2.6 (`required_ruby_version` in `cregis-cdk-openplatform.gemspec`) |
| Runtime dependencies | No third-party gems, standard library only: `net/http`, `json`, `digest`, `openssl`, `securerandom` |
| Tests | Standard library `minitest`, fully offline (`rake test`) |
| Network | Reachable open platform gateway `base_url` (local / SIT / production, see [Environment URLs](#environment-urls)) |

---

## Installation

```bash
gem install cregis-cdk-openplatform
```

Or in `Gemfile`:

```ruby
gem 'cregis-cdk-openplatform', '~> 0.1'
```

```ruby
require 'cregis_cdk_openplatform'
```

- Gem name: `cregis-cdk-openplatform`
- Require path: `cregis_cdk_openplatform`
- Module: `CregisCdk::OpenPlatform` (`CregisCdk::OpenPlatform::Client` / `SDK` are compatibility aliases of `CregisCdk::OpenPlatform::CregisCdkClient`)

---

## Quick Start

Full flow: create a client → get the authorization URL → query unit accounts → initiate a payout → submit the approval task.

```ruby
require 'cregis_cdk_openplatform'

client = CregisCdk::OpenPlatform::CregisCdkClient.new(
  base_url: 'http://127.0.0.1:1000', # Local; see "Environment URLs" for SIT / production
  app_id: '00000000-0000-4000-8000-000000000000',
  app_secret: 'your-app-secret'
)

# 1. Get the authorization URL (Basic signature) and hand it to the frontend to open the authorization page
#    Note: the current gateway serializes permissions as JSON, but the authorization page splits by comma;
#    passing a non-empty array causes authorization page initialization to fail, so permissions is omitted here (defaults to ['read']).
auth = client.get_authorization_url(
  state: 'state-123',
  callback: 'https://your-app.example/callback',
  token: 'your-user-token'
)
puts auth['authorizeUrl']
puts auth['expiresIn']

# 2. After authorization completes, the authorization page returns authorizationId; save it as authorization_id in your backend
authorization_id = '11111111-1111-4111-8111-111111111111'
unit_id = 123

# 3. Query vault unit accounts (Resource signature)
accounts = client.list_unit_account(authorization_id, unit_id)

# 4. Initiate a payout (Resource signature; returns the approval task task)
task = client.create_payout(
  authorization_id,
  {
    unitId: unit_id,
    fromAccountId: 456,
    fromAddress: '0x0000000000000000000000000000000000000001',
    payTo: [{ to: '0x0000000000000000000000000000000000000002', amount: 1.5 }],
    coinId: 'CLCC',
    network: 'ethereum-sepolia',
    orderId: 'ORD-20260101-001',
    merchantType: 'NON_FINANCIAL_CORPORATE'
  }
)

# 5. After the task is signed, submit for approval (Resource signature)
#    The submit_task response usually has no data; in that case the full response body Hash is returned
client.submit_task(
  authorization_id,
  task['taskId'],
  { confirmed: true, signatures: { 'signer-id' => ['signature-1'] } }
)
```

Request parameter Hashes use the camelCase field names defined by the API, and keys may be either Symbols or Strings; responses are always returned as "string-keyed Hash / Array".

---

## Configuration

```ruby
client = CregisCdk::OpenPlatform::CregisCdkClient.new(
  base_url: 'https://custody-sit.cregis.ae/openplatform',
  app_id: '00000000-0000-4000-8000-000000000000',
  app_secret: 'your-app-secret',
  timeout: 30,                                # Request timeout in seconds, default 30
  debug: false,                               # Whether to output debug logs, default false
  callback_timestamp_tolerance_ms: 300_000,   # Callback timestamp tolerance window (ms), default 5 minutes; set to 0 to disable the replay window check
  transport: nil                              # Optional: custom HTTP transport (for testing, see below)
)
```

### Configuration Parameters

| Option | Required | Default | Description |
| --- | --- | --- | --- |
| `base_url` | Yes | - | Gateway base address, e.g. `https://custody-sit.cregis.ae/openplatform` |
| `app_id` | Yes | - | App ID, must be a UUID (validation rules match the Node SDK) |
| `app_secret` | Yes | - | App secret, never appears in logs or `config` |
| `timeout` | No | `30` | Request timeout (**seconds**). The Node SDK uses milliseconds; note the unit when migrating |
| `debug` | No | `false` | Output request URLs and callback verification debug logs |
| `callback_timestamp_tolerance_ms` | No | `300000` | Allowed clock skew for callback `X-Timestamp` (milliseconds); `0` disables the window check |
| `transport` | No | `Transports::NetHttp` | Custom HTTP transport; interface described below |

Notes:

- A Hash can also be passed (including camelCase string keys such as `'baseUrl'`, `'appId'`, `'appSecret'`, `'callbackTimestampToleranceMs'`):
  ```ruby
  CregisCdk::OpenPlatform::CregisCdkClient.new(
    'baseUrl' => 'https://custody-sit.cregis.ae/openplatform',
    'appId' => '...',
    'appSecret' => '...'
  )
  ```
- Missing or invalid configuration raises `SDKError` with `code` being `CONFIG_MISSING_BASE_URL` / `CONFIG_MISSING_APP_ID` / `CONFIG_INVALID_APP_ID` / `CONFIG_MISSING_APP_SECRET`.
- `client.config` returns a configuration Hash without `app_secret` (`base_url` / `app_id` / `timeout` / `debug`); `client.get_config` is an alias.
- `CregisCdk::OpenPlatform::SDK` is an alias of `Client`.

### Custom HTTP Transport

`Client` supports injecting a `transport`, so unit tests can run without a real network, or you can replace the HTTP implementation. The default implementation is `CregisCdk::OpenPlatform::Transports::NetHttp` (based on standard library `Net::HTTP`, supporting HTTPS and timeouts). A transport must implement:

```ruby
# The returned object must respond to #code (HTTP status, String or Integer) and #body (response body String)
def request(method:, url:, headers: {}, body: nil, timeout: nil)
```

Example:

```ruby
FakeResponse = Struct.new(:code, :body)

class FakeTransport
  attr_reader :requests

  def initialize(responses = [])
    @responses = responses
    @requests = []
  end

  def request(method:, url:, headers: {}, body: nil, timeout: nil)
    @requests << { method: method, url: url, headers: headers, body: body, timeout: timeout }
    @responses.shift
  end
end

transport = FakeTransport.new([
  FakeResponse.new('200', '{"code":200,"message":"ok","data":{"ok":true}}')
])
client = CregisCdk::OpenPlatform::CregisCdkClient.new(
  base_url: 'https://example.test/openplatform',
  app_id: '00000000-0000-4000-8000-000000000000',
  app_secret: 'test-secret',
  transport: transport
)

result = client.get_authorization_url(state: 's')
# => { "ok" => true }
```

---

## Authentication & Signing

### Two Types of Signatures

The SDK computes them automatically; no manual handling is needed:

| Scenario | Signature string | APIs used |
|------|--------|----------|
| Basic | `MD5(appSecret + appId + timestamp + nonce + MD5(sortedBusinessJSON))` | `get_authorization_url`, `register_merchant` (when `authorization_id` is not passed) |
| Resource | `MD5(appSecret + appId + authorizationId + timestamp + nonce + MD5(sortedBusinessJSON))` | All other business APIs, and `register_merchant` when `authorization_id` is passed |

- `timestamp`: the current Unix **second**-level timestamp.
- `nonce`: a 32-character alphanumeric string randomly generated per request (`SecureRandom`).
- The request body is always `{"basic": {...}, "business": {...}}`. `basic` contains `appId`, `timestamp`, `nonce`, `signature`; Resource signatures additionally contain `authorizationId`.

### sortedBusinessJSON Rules

Before computing the MD5, `business` is recursively sorted and serialized in a format consistent with JavaScript `JSON.stringify`:

- Object keys are recursively sorted (matching the UTF-16 code unit order of JS `Array.prototype.sort`); array elements keep their original order, but objects inside arrays also have their keys sorted;
- Fields whose value is `nil` in an object do not participate in signing (matching Node dropping `null` / `undefined`);
- `nil` inside arrays is serialized as `{}` (matching Node `sortKeys(null) -> {}`);
- Chinese and other Unicode characters are not escaped; number formatting matches JavaScript (e.g. `100.0` outputs `100`, `1e21` outputs `1e+21`, `-0.0` outputs `0`, `NaN` / `Infinity` output `null`), ensuring the signature matches the gateway's re-serialization.

### Request Body Structure

```json
{
  "basic": {
    "appId": "00000000-0000-4000-8000-000000000000",
    "timestamp": 1742947200,
    "nonce": "abc123def456...",
    "signature": "ef2f001fc1afbd56b4008bef79bda694"
  },
  "business": {}
}
```

The `basic` of a Resource signature additionally contains `"authorizationId": "11111111-1111-4111-8111-111111111111"`; a Basic signature does not contain `authorizationId`.

### SDK Identification Headers

Every request carries:

| Header | Value |
| --- | --- |
| `Content-Type` | `application/json` |
| `User-Agent` | `cregis-cdk/openplatform-ruby/0.1.0 (ruby)` |
| `X-SDK-Name` | `cregis-cdk/openplatform-ruby` |
| `X-SDK-Version` | `0.1.0` |
| `X-SDK-Language` | `ruby` |

### Signature Helper Methods

Helper methods provided by `CregisCdk::OpenPlatform::Signature` (`calculate_*` / `build_*` accept keyword arguments or a single Hash, with keys supporting both snake_case and camelCase):

```ruby
Signature = CregisCdk::OpenPlatform::Signature

Signature.md5('{}')
Signature.generate_nonce              # 32-character alphanumeric
Signature.generate_nonce(16)          # specify length
Signature.get_timestamp               # Unix seconds
Signature.valid_uuid?(value)
Signature.sort_keys(obj)              # recursively sort and drop nil in objects
Signature.serialize_with_sorted_keys(obj)
Signature.calculate_basic_signature(
  app_id: '...', app_secret: '...', timestamp: 1_742_947_200, nonce: '...', business: {}
)
Signature.calculate_resource_signature(
  app_id: '...', app_secret: '...', authorization_id: '...',
  timestamp: 1_742_947_200, nonce: '...', business: {}
)
Signature.build_basic_info(...)
Signature.build_basic_info_with_authorization(...)
Signature.timestamp_valid?(timestamp, 300)
```

Signature reference vectors (consistent with the Node SDK tests):

```ruby
app_id = '00000000-0000-4000-8000-000000000000'
app_secret = 'test-app-secret'
authorization_id = '11111111-1111-4111-8111-111111111111'
timestamp = 1_742_947_200
nonce = 'abc123def456'
business = { key: 'value' }

Signature.calculate_basic_signature(
  app_id: app_id, app_secret: app_secret, timestamp: timestamp, nonce: nonce, business: business
)
# => "ef2f001fc1afbd56b4008bef79bda694"

Signature.calculate_resource_signature(
  app_id: app_id, app_secret: app_secret, authorization_id: authorization_id,
  timestamp: timestamp, nonce: nonce, business: business
)
# => "68002763ce9a8b5ca6f5a2d9199056d6"
```

---

## API Reference

### Conventions

- All APIs use `POST`, with paths relative to `base_url`; the `SDK` automatically prepends `/api/thirdparty/...`.
- Signing: apart from `get_authorization_url` and `register_merchant` without `authorization_id`, which use **Basic** signing, all other APIs use **Resource** signing.
- Request parameter Hash keys may be Symbol or String; request field names follow the API's camelCase, while `options` / query-style top-level fields additionally accept snake_case (e.g. `page_size` / `pageSize`); the SDK automatically converts them to the API field names before signing and sending (only fields defined by the API are extracted; the rest are ignored; for nested business objects, pass them using the API field names).
- Responses are uniformly `{ code, message, data, traceId }`: when `code` is `0` or `200`, `data` is returned (the unwrapped string-keyed Hash / Array); if the response has no `data` field, the entire response body Hash is returned; when `data` is `null`, `nil` is returned; any other `code` raises `SDKError`.
- Paginated responses keep the raw API structure (the SDK does not normalize pagination wrappers).
- `authorizationId` usually comes from the `authorizationId` returned by the authorization page / Web SDK after the user authorizes; `POST /api/thirdparty/oauth/verify` is an internal interface of the Custody backend callback gateway, not a developer API, and the SDK provides no corresponding method.

### OAuth Authorization

> The authorization page language is carried by the returned `authorizeUrl`: the gateway writes a `language` parameter based on the request language (`Accept-Language`, `zh` / `en`), and the authorization page follows it automatically — no extra parameter is needed.

| Method | HTTP Endpoint | Signature | Request Fields | Returns |
| --- | --- | --- | --- | --- |
| `get_authorization_url(params)` | `POST /api/thirdparty/oauth/authorizeUrl` | Basic | `state`, `callback` (optional), `token` (optional), `permissions` (optional, recommended to omit, see notes); `redirectUri` is deprecated and will not be sent | `{ 'authorizeUrl' => ..., 'expiresIn' => ... }` |

> The current gateway writes `permissions` into the URL with `JSON.stringify`, but the authorization page splits by comma; passing a non-empty array causes authorization page initialization to fail, so it is recommended to omit it (the authorization page defaults to `['read']`). `callback` is the callback notification address after successful authorization, and `token` is a developer-defined token (returned verbatim in the callback).

### Treasury Unit

| Method | HTTP Endpoint | Signature | Request Fields | Returns |
| --- | --- | --- | --- | --- |
| `create_treasury_unit(authorization_id, request)` | `POST /api/thirdparty/treasury/create` | Resource | `unitName`, `businessScope`, `topology`, `coinIds`, `primaryManager`, `payoutManager`, `businessPurpose`, `primaryWhiteList`, `primaryAnycallRules`, `payinAnycallRules`, `payoutAnycallRules`, `autoSignUrl`, `thirdPartyEcode`, `remark` | Vault unit Hash |
| `create_custom_unit(authorization_id, request)` | `POST /api/thirdparty/treasury/create-custom` | Resource | `unitName`, `topology`, `businessScope`, `isSmart`, `coinIds`, `customUnitDTOs`, `whitelistRules`, `fundControls`, `thirdPartyEcode`, `remark` | Vault unit Hash |
| `list_treasury_units(authorization_id, options = {})` | `POST /api/thirdparty/treasury/list` | Resource | `pageSize`, `pageNum`, `sortFields` | Vault unit array |

### Address Management

| Method | HTTP Endpoint | Signature | Request Fields | Returns |
| --- | --- | --- | --- | --- |
| `get_treasury_unit_address(authorization_id, request)` | `POST /api/thirdparty/treasury/address` | Resource | `unitId`, `accountType`, `pageSize`, `pageNum`, `coinId`, `network` | Paginated address data |
| `get_unit_address_by_account(authorization_id, cus_account_id, request = {})` | `POST /api/thirdparty/treasury/address-by-account/{cusAccountId}` | Resource | Path parameter `cus_account_id`; request fields `unitId`, `accountType`, `pageSize`, `pageNum`, `coinId`, `network` | Paginated address data |
| `list_unit_account(authorization_id, unit_id)` | `POST /api/thirdparty/treasury/list-unit-account/{unitId}` | Resource | Path parameter `unit_id` | Account array |
| `create_unit_address(authorization_id, request)` | `POST /api/thirdparty/treasury/create-unit-address/{unitId}/{accountType}/{network}/{coinId}/{number}` | Resource | `unitId`, `accountType`, `network`, `coinId`, `number` (all path parameters, each URL-encoded; request body is empty `{}`) | Address array |
| `create_unit_address_by_account(authorization_id, cus_account_id, number)` | `POST /api/thirdparty/treasury/create-unit-address-by-account/{cusAccountId}/{number}` | Resource | Path parameters `cus_account_id`, `number` | Address array |

### Merchant / User / Board

| Method | HTTP Endpoint | Signature | Request Fields | Returns |
| --- | --- | --- | --- | --- |
| `register_merchant(request, authorization_id = nil)` | `POST /api/thirdparty/merchant/register` | Basic (when `authorization_id` is not passed) / Resource (when passed) | `legalName`, `appId`, `alias`, `email`, `dbaName`, `jurisdiction`, `registrationNumber`, `dateOfIncorporation`, `taxId`, `entityType`, `networks`, `owner` | `{ 'ecode', 'vaultCode', 'authorizedId', 'alreadyExists', 'merchant' }` etc. |
| `add_user(authorization_id, request)` | `POST /api/thirdparty/user/add` | Resource | `email`, `password`, `publicKey`, `ecode`, `role` | Console user Hash |
| `init_board(authorization_id, request)` | `POST /api/thirdparty/board/init` | Resource | `guardians`, `threshold`, `lang`, `note` | Board Hash |
| `update_board(authorization_id, request)` | `POST /api/thirdparty/board/update` | Resource | `guardians`, `threshold`, `businessId`, `lang`, `note`, `validUntilTime` | Audit task Hash |

> When `register_merchant` is passed the optional `authorization_id`, it signs with Resource (carried in `basic.authorizationId`), and the gateway validates the authorization record accordingly and determines the ownership. Typical scenario: hosting a customer enterprise in the **DEDICATED enterprise TEE** environment already enabled for that enterprise — just pass that enterprise's `authorization_id`.

### Coins / Fund Controls / Whitelist

| Method | HTTP Endpoint | Signature | Request Fields | Returns |
| --- | --- | --- | --- | --- |
| `add_coins(authorization_id, request)` | `POST /api/thirdparty/treasury/add-coins` | Resource | `treasuryUnitId`, `coinIds`, `accountFundControls`, `note` | Audit task array |
| `update_fund_control(authorization_id, request)` | `POST /api/thirdparty/treasury/fund-control-update` | Resource | `cusAccountId`, `treasuryUnitId`, `businessId`, `fundControls`, `note` | Audit task Hash |
| `update_whitelist(authorization_id, request)` | `POST /api/thirdparty/treasury/whitelist-update` | Resource | `addItems`, `removeItems`, `treasuryUnitId`, `cusAccountId`, `allowListEnabled`, `businessId`, `lang`, `note` | Audit task Hash |

### Payout & Pooling

| Method | HTTP Endpoint | Signature | Request Fields | Returns |
| --- | --- | --- | --- | --- |
| `pooling(authorization_id, request)` | `POST /api/thirdparty/treasury/pooling` | Resource | `unitId`, `fromAccountId`, `address`, `amount`, `coinId`, `network`, `lang`, `note`, `includes`, `excludes` | Transfer-out order Hash |
| `create_payout(authorization_id, request)` | `POST /api/thirdparty/treasury/payout` | Resource | `payTo`, `fromAccountId`, `unitId`, `coinId`, `network`, `fromAddress`, `orderId`, `operation`, `toCusAccountId`, `username`, `userId`, `note`, `lang`, `initiator`, `merchantType`, `travelRule` | Audit task Hash |
| `list_transfer_out_orders(authorization_id, options = {})` | `POST /api/thirdparty/treasury/transfer-out-orders` | Resource | `pageIndex`, `pageSize`, `sortFields`, `queryList` | Paginated transfer-out orders |
| `list_transfer_in_orders(authorization_id, options = {})` | `POST /api/thirdparty/treasury/transfer-in-orders` | Resource | `pageIndex`, `pageSize`, `sortFields`, `queryList` | Paginated transfer-in orders |

### Task Approval

| Method | HTTP Endpoint | Signature | Request Fields | Returns |
| --- | --- | --- | --- | --- |
| `submit_task(authorization_id, task_id, request)` | `POST /api/thirdparty/treasury/submit-task/{taskId}` | Resource | Path parameter `task_id`; `signatures`, `confirmed` | Response `data`; when there is no `data`, the full response body Hash is returned |
| `list_tasks(authorization_id, options = {})` | `POST /api/thirdparty/treasury/tasks` | Resource | `pageNum`, `pageSize`, `businessId`, `taskType`, `taskId`, `state` | Paginated audit tasks |
| `get_task_detail(authorization_id, query)` | `POST /api/thirdparty/task/detail` | Resource | `businessId`, `taskType` | Audit task array (no pagination wrapper) |

### Transaction Records

| Method | HTTP Endpoint | Signature | Request Fields | Returns |
| --- | --- | --- | --- | --- |
| `list_activities(authorization_id, options = {})` | `POST /api/thirdparty/treasury/activities` | Resource | `pageIndex`, `pageSize`, `sortFields`, `queryList` | Paginated activity records |
| `list_fund_records(authorization_id, options = {})` | `POST /api/thirdparty/treasury/fund-records` | Resource | `pageIndex`, `pageSize`, `sortFields`, `queryList` | Paginated account fund records |
| `list_unit_fund_records(authorization_id, options = {})` | `POST /api/thirdparty/treasury/unit-fund-records` | Resource | `pageIndex`, `pageSize`, `sortFields`, `queryList` | Paginated unit fund records |

### Callback Handling

| Method | HTTP Endpoint | Signature | Request Fields | Returns |
| --- | --- | --- | --- | --- |
| `on_callback(headers, body) { \|payload, event\| ... }` | - | - | Callback signature verification, see [Callback Signature Verification](#callback-signature-verification) | Return value of the callback block |

### Request Examples

```ruby
authorization_id = '11111111-1111-4111-8111-111111111111'

# List vault units (options supports snake_case)
units = client.list_treasury_units(authorization_id, page_size: 20, page_num: 1)

# Add coins to a vault unit
tasks = client.add_coins(
  authorization_id,
  {
    treasuryUnitId: 123,
    coinIds: [{ coinId: 'CLCC', network: 'ethereum-sepolia' }],
    note: 'add CLCC'
  }
)

# Create a payout order
task = client.create_payout(
  authorization_id,
  {
    payTo: [{ to: '0xRecipient', amount: 1.5 }],
    fromAccountId: 456,
    unitId: 123,
    coinId: 'CLCC',
    network: 'ethereum-sepolia',
    fromAddress: '0xFrom',
    orderId: 'ORD-20260101-001',
    operation: 'payout',
    merchantType: 'NON_FINANCIAL_CORPORATE'
  }
)

# List tasks
tasks = client.list_tasks(authorization_id, page_num: 1, page_size: 20, task_type: 'orders')

# Submit the task
client.submit_task(
  authorization_id,
  task['taskId'],
  { confirmed: true, signatures: { 'signer-id' => ['signature-1'] } }
)
```

---

## Callback Signature Verification

Callback signature algorithm (consistent with Node SDK `callback.service.ts`):

```
No event: HMAC-SHA256(appSecret, appId + "." + timestamp + "." + md5(sortedJSON(data)))
With event: HMAC-SHA256(appSecret, appId + "." + event + "." + timestamp + "." + md5(sortedJSON(data)))
```

- `timestamp`: Unix **millisecond** timestamp string (request header `X-Timestamp`).
- `event`: request header `X-Event`, present only for global event callbacks; when absent or an empty string, the signature does not include the `event` segment.
- `data`: the callback request body (parsed JSON), participates in signing and can detect request body tampering; its keys are recursively sorted before MD5 (note: here `null` values are kept in serialization, and `null` array elements are also kept as `null`, which differs from the dropping rule of `sortKeys` for request signing, and matches the Node implementation).
- `signature`: request header `X-Signature`, may carry a `sha256=` prefix, which the SDK automatically strips before comparison.

### Using `Client#on_callback`

```ruby
require 'json'

# Web framework example (using Rack / Sinatra as an example)
raw_body = request.body.read
body = JSON.parse(raw_body)

begin
  client.on_callback(request.env, body) do |payload, event|
    # payload is the parsed Hash (string keys), event is X-Event and may be nil
    case event
    when 'transaction.completed'
      handle_transaction_completed(payload)
    when nil
      handle_business_callback(payload)
    end
  end
  status 200
rescue CregisCdk::OpenPlatform::SDKError => e
  if e.code == CregisCdk::OpenPlatform::SDKErrorCode::SIGNATURE_INVALID
    status 401
  else
    raise
  end
end
```

`on_callback` supports three calling styles:

```ruby
client.on_callback(headers, body) { |payload, event| ... }
client.on_callback(headers: headers, body: body) { |payload, event| ... }
client.on_callback({ headers: headers, body: body }) { |payload, event| ... }
```

Verification order (consistent with the Node SDK):

1. Missing required request headers `X-Signature`, `X-Timestamp`, `X-App-Id` → `SIGNATURE_INVALID`;
2. `X-App-Id` must equal the configured `app_id`;
3. When `callback_timestamp_tolerance_ms > 0`, the difference between `X-Timestamp` and the current time must be within the tolerance window (default 5 minutes);
4. The HMAC-SHA256 signature must verify (including the request body `data`);
5. If all pass, the block is invoked with `(payload, event)`, and its return value becomes the return value of `on_callback`; a missing block raises `ArgumentError`.

Notes:

- **Do not modify the parsed body before verification** (e.g. type conversion, removing empty fields, trimming strings), otherwise the signature will not match; use the original JSON parse result.
- `headers` may be a plain Hash (case-insensitive keys), and is also compatible with Rack `request.env`'s `HTTP_X_SIGNATURE` / `HTTP_X_TIMESTAMP` / `HTTP_X_APP_ID` / `HTTP_X_EVENT` form; array-form header values take the first value.
- Failed verification raises `SDKError` with `code == 'SIGNATURE_INVALID'`.

### Using `CallbackService` Directly

```ruby
service = CregisCdk::OpenPlatform::CallbackService.new

signature = service.build_signature(
  app_secret: 'your-app-secret',
  app_id: '00000000-0000-4000-8000-000000000000',
  timestamp: '1713600000000',
  event: 'transaction.completed',
  data: { 'taskId' => 'T-1', 'amount' => '100' }
)

valid = service.verify_signature(
  app_secret: 'your-app-secret',
  app_id: '00000000-0000-4000-8000-000000000000',
  timestamp: '1713600000000',
  event: 'transaction.completed',
  signature: signature,
  data: { 'taskId' => 'T-1', 'amount' => '100' }
)
# => true
```

`verify_signature` uses constant-time comparison; when `data` is omitted, the digest segment is not appended to the signature. `on_callback` additionally handles `X-App-Id` binding and the time-window anti-replay check; in production it is recommended to use `on_callback` directly.

---

## Error Handling

All SDK exceptions are `CregisCdk::OpenPlatform::SDKError < StandardError`.

```ruby
begin
  client.pooling(authorization_id, pooling_request)
rescue CregisCdk::OpenPlatform::SDKError => e
  puts e.code            # Error code (SDKErrorCode constant or raw numeric code)
  puts e.error_code      # Alias of e.code
  puts e.http_status     # HTTP status code (may be nil; 0 for network errors)
  puts e.trace_id        # Gateway traceId (may be present)
  puts e.api_code        # Gateway / custody raw business code (numeric, may be nil)
  puts e.api_constant    # Custody business symbolic name, e.g. 'BOARD_NOT_EXIST' (may be nil; e.constant is an alias)
  puts e.api_meaning     # Custody business English meaning (may be nil)
  puts e.category        # 'VALIDATION' | 'AUTH' | 'STATE' | 'CAPACITY' | 'INFRA' (may be nil)
  puts e.is_retryable    # Whether retryable (also e.retryable?)
  puts e.details         # Extra info: { 'traceId' => ..., 'apiCode' => ... }
  puts e.message
  puts e.to_h            # Structured Hash (e.to_json serializes to JSON)
end
```

Determination of HTTP / transport errors:

- 2xx with a `{ code, message, data, traceId }` response body and `code` of `0` or `200`: returns `data` (when there is no `data` field the whole response body is returned; when `data` is `null`, `nil` is returned).
- 2xx but the response is not valid JSON → `API_ERROR` (`Invalid JSON response: ...`); missing `code` field → `API_ERROR` (`Invalid API response: missing code`).
- Non-2xx and the response body contains `code` → mapped by business code; otherwise mapped by HTTP status (`>= 500` → `API_SERVER_ERROR`, others → `API_ERROR`, with the status description as the message).
- Timeout → `HTTP_TIMEOUT` (`http_status` is `0`); other network exceptions → `HTTP_NETWORK_ERROR` (`http_status` is `0`).

`e.is_retryable` / `e.retryable?`: timeouts / network errors, HTTP 5xx, and the no-HTTP-status case are determined by `RETRYABLE_CODES`; custody business codes follow the registry's `retryable` flag (most business errors are not retryable; the `INFRA` category is retryable).

### Error Code Categories

`CregisCdk::OpenPlatform::SDKErrorCode` constants:

| Category | Constants |
| --- | --- |
| Configuration | `CONFIG_MISSING_BASE_URL`, `CONFIG_MISSING_APP_ID`, `CONFIG_MISSING_APP_SECRET`, `CONFIG_INVALID_APP_ID` |
| Token | `TOKEN_NOT_FOUND`, `TOKEN_EXPIRED`, `TOKEN_REFRESH_FAILED` |
| Signature | `SIGNATURE_INVALID`, `SIGNATURE_TIMESTAMP_INVALID`, `SIGNATURE_NONCE_MISSING` |
| HTTP / Network | `HTTP_REQUEST_FAILED`, `HTTP_TIMEOUT`, `HTTP_NETWORK_ERROR` |
| API Gateway | `API_ERROR`, `API_UNAUTHORIZED`, `API_FORBIDDEN`, `API_NOT_FOUND`, `API_CONFLICT`, `API_RATE_LIMITED`, `API_SERVER_ERROR` |
| Parameter Validation | `VALIDATION_ERROR`, `VALIDATION_MISSING_REQUIRED`, `VALIDATION_INVALID_FORMAT` |
| Custody Business | `CUSTODY_VALIDATION_ERROR`, `CUSTODY_STATE_ERROR`, `CUSTODY_RESOURCE_NOT_EXISTS`, `CUSTODY_INSUFFICIENT_FUNDS`, `CUSTODY_BUSINESS_ERROR` |

### Gateway Code Mapping

Gateway code mapping summary (consistent with the Node SDK):

| API Business Code | SDK `code` |
| --- | --- |
| `40001` | `VALIDATION_MISSING_REQUIRED` |
| `40002` | `VALIDATION_INVALID_FORMAT` |
| `40101`–`40107` | `API_UNAUTHORIZED` |
| `40301` | `API_FORBIDDEN` |
| `40401` | `API_NOT_FOUND` |
| `40901`, `40902` | `API_CONFLICT` |
| `42901` | `API_RATE_LIMITED` |
| `500`, `50001`, `50301` | `API_SERVER_ERROR` |
| Other `40000..49999` | `API_ERROR` (message includes `[code]`) |
| Other | `API_ERROR` |

### Custody Business Code Mapping

Custody business codes (`CregisCdk::OpenPlatform::CUSTODY_ERROR_INFO`, 35 entries in total, containing `constant` / `meaning` / `meaning_zh` / `category` / `retryable`):

| Custody Business Code | SDK `code` |
| --- | --- |
| `400103 THIRD_PARTY_RESOURCE_KEY_NOT_EXISTS` | `CUSTODY_RESOURCE_NOT_EXISTS` |
| `300004 ACCOUNT_BALANCE_NOT_ENOUGH`, `400440 ADDRESS_BALANCE_NOT_ENOUGH` | `CUSTODY_INSUFFICIENT_FUNDS` |
| Custody codes with `category == 'VALIDATION'` (e.g. `400216 NETWORK_NOT_SUPPORT`) | `CUSTODY_VALIDATION_ERROR` |
| Custody codes with `category == 'STATE'` (e.g. `400030 BOARD_NOT_EXIST`) | `CUSTODY_STATE_ERROR` |
| Other custody codes (`AUTH` / `CAPACITY` / `INFRA`) | `CUSTODY_BUSINESS_ERROR` |

The original information is also preserved:

- `error.api_code`: the raw numeric business code;
- `error.api_constant` (alias `error.constant`): the symbolic name, e.g. `BOARD_NOT_EXIST`;
- `error.api_meaning`: the English description; `CregisCdk::OpenPlatform::CUSTODY_ERROR_INFO[code].meaning_zh` is the Chinese description;
- `error.category`: `VALIDATION` / `AUTH` / `STATE` / `CAPACITY` / `INFRA`;
- `error.is_retryable`: for custody codes, follows the registry's `retryable` flag.

Helper methods:

```ruby
CregisCdk::OpenPlatform.custody_error?(error)        # Whether it is a custody business code error
CregisCdk::OpenPlatform.retryable_error?(error)      # Whether it is retryable
CregisCdk::OpenPlatform.custody_error_info(400030)   # => CustodyErrorInfo or nil
CregisCdk::OpenPlatform::CUSTODY_ERROR_INFO[400030]
CregisCdk::OpenPlatform::CustodyErrorCode            # Custody business code constants (e.g. BOARD_NOT_EXIST = 400030)
CregisCdk::OpenPlatform::ERROR_CODE_MESSAGES[code]   # Readable message for each SDKErrorCode (ErrorCodeMessages is an alias)
```

Retry example:

```ruby
begin
  client.create_payout(authorization_id, request)
rescue CregisCdk::OpenPlatform::SDKError => e
  if CregisCdk::OpenPlatform.retryable_error?(e)
    # Exponential backoff retry (network timeouts, 5xx, retryable INFRA custody errors, etc.)
    retry_with_backoff
  elsif CregisCdk::OpenPlatform.custody_error?(e)
    # Business error (e.g. BOARD_NOT_EXIST / insufficient balance); fix the parameters before calling again
    warn "custody error #{e.api_code} #{e.api_constant}: #{e.message}"
  else
    raise
  end
end
```

Note: for custody codes, `is_retryable` follows the registry (e.g. `400441 ADDRESS_BALANCE_CHECK_FAILED` is `true`, `400030 BOARD_NOT_EXIST` is `false`); other errors follow the Node SDK's determination rules.

---

## Environment URLs

| Environment | `base_url` |
|------|------------|
| Local | `http://127.0.0.1:1000` |
| SIT sandbox | `https://custody-sit.cregis.ae/openplatform` |
| Keyfort sandbox | `https://custody.cregis.ae/openplatform` |
| Keyfort production | `https://keyfort.cregis.com/openplatform` |

The SDK prepends `/api/thirdparty/...` paths itself; `base_url` may or may not have a trailing slash (it is normalized automatically).

---

## Related Links

| Resource | Link |
|------|------|
| Website | <https://cregis-cdk.github.io> |
| GitHub Organization | <https://github.com/cregis-cdk> |
| Ruby SDK | <https://github.com/cregis-cdk/openplatform-ruby> |
| Node.js SDK | <https://github.com/cregis-cdk/openplatform-node> |
| Java SDK | <https://github.com/cregis-cdk/openplatform-java> |
| Python SDK | <https://github.com/cregis-cdk/openplatform-python> |
| Go SDK | <https://github.com/cregis-cdk/openplatform-go> |
| Rust SDK | <https://github.com/cregis-cdk/openplatform-rust> |
| PHP SDK | <https://github.com/cregis-cdk/openplatform-php> |
| Web SDK | <https://github.com/cregis-cdk/openplatform-webkit> |
| Issue Feedback | <https://github.com/cregis-cdk/openplatform-ruby/issues> |

Local offline tests (based on standard library `minitest`, no network required):

```bash
rake test
# Or run individually
ruby -Ilib:test test/signature_test.rb
```

CI (`.github/workflows/ci.yml`) runs `rake test` on Ruby 2.6 – 3.3.

---

## License

MIT License, see [LICENSE](LICENSE) for details.
