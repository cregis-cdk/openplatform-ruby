<p align="center"><a href="./README.en.md">English</a> | 简体中文</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/cregis-cdk/.github/main/assets/logo-horizontal-white.svg">
    <img src="https://raw.githubusercontent.com/cregis-cdk/.github/main/assets/logo-horizontal.svg" width="320" alt="Cregis CDK">
  </picture>
</p>

<p align="center">
  <a href="https://cregis-cdk.github.io">官网</a> ·
  <a href="https://github.com/cregis-cdk">GitHub 组织</a> ·
  <a href="https://github.com/cregis-cdk/openplatform-ruby">Ruby SDK</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="License: MIT">
  <img src="https://img.shields.io/badge/ruby-%3E%3D%202.6-CC342D.svg" alt="Ruby >= 2.6">
  <img src="https://img.shields.io/badge/gem-cregis--cdk--openplatform-CC342D.svg" alt="Gem: cregis-cdk-openplatform">
</p>

# Cregis OpenPlatform Ruby SDK

**当前版本：0.1.0** · Gem：`cregis-cdk-openplatform` · 模块：`CregisCdk::OpenPlatform`

---

## 简介

Cregis 托管开放平台官方 Ruby SDK（服务端），覆盖 **OAuth 授权、财务单元（Treasury Unit）、地址管理、商户 / 用户 / Board、币种 / 资金控制 / 白名单、出金与归集、任务审批、交易记录查询、回调验签**，共 26 个第三方业务接口，另提供回调验签 `on_callback` 与配置查询 `config`。

**特性要点**

- **零运行时依赖**：仅使用 Ruby 标准库（`net/http`、`json`、`digest`、`openssl`、`securerandom`）
- 支持 **Ruby >= 2.6**
- 自动签名：Basic（OAuth 授权、商户注册）与 Resource（其他业务接口，含 `authorizationId`）
- 签名序列化（key 递归排序、JS 数字格式、`nil` 处理）与 Node / Java SDK 及网关校验逻辑一致
- 统一错误模型 `SDKError`：保留网关 / custody 业务码 `api_code`、`trace_id`、常量名 `api_constant`、分类与是否可重试
- 回调验签：HMAC-SHA256 + `X-App-Id` 校验 + `X-Timestamp` 重放窗口
- 可注入自定义 HTTP Transport，便于离线测试 / 代理
- 响应为字符串键的 Hash / Array，未引入类型化模型类

---

## 接入模式与金库环境

开放平台支持三种接入模式。**金库运行环境（TEE）随创建方式与授权主体确定**：

| 接入模式 | 身份关系 | 授权与调用 | 金库环境由谁决定 |
| --- | --- | --- | --- |
| 1. 目标企业授权开发者代操作 | 开发者无 Custody 企业身份，目标企业有 | 目标企业完成授权页授权，开发者用 `authorizationId` 代目标企业创建财务单元、发起出金等 | 目标企业（其在 Custody 的企业环境） |
| 2. 开发者自有企业，创建财务单元供目标客户使用 | 开发者有 Custody 企业身份，目标客户无需有 | 开发者企业授权自己的应用，再创建财务单元直接给目标客户使用 | 开发者企业（DEDICATED 企业使用独立 TEE） |
| 3. 开发者自有企业，代目标客户创建企业 | 开发者有 Custody 企业身份，客户企业由平台代建 | 宿主企业（开发者自己的企业）先完成授权，再调用 `registerMerchant` 代建客户企业、金库与项目 | 宿主企业授权决定共享范围（见下） |

**金库运行环境（TEE）说明**

- 通过 **Custody 平台直接创建**的企业是 **DEDICATED 企业**，拥有独立 TEE 环境。
- 通过**三方平台接口**（`merchant/register`）创建的企业都是 **SHARED 共享 TEE 类型**，分两种共享模式：
  - **公共安全域**：没有独立的 DEDICATED 企业提供 TEE 环境时，企业共享平台公共 TEE 安全环境。
  - **私有安全域**：业务服务商（开发者）在 Custody 注册了 DEDICATED 企业时，其为商户代建的企业共享该独立 TEE（私有安全域）。
- 模式 3 代建企业的环境归属由宿主企业授权自动确定，无需自行传入环境参数。
- 本 SDK 对应方法：授权 `client.get_authorization_url(...)`；模式 3 代建企业 `client.register_merchant(request, authorization_id)`。

---

## 目录

- [简介](#简介)
- [接入模式与金库环境](#接入模式与金库环境)
- [环境要求](#环境要求)
- [安装](#安装)
- [快速开始](#快速开始)
- [配置](#配置)
- [认证与签名](#认证与签名)
- [API Reference](#api-reference)
  - [OAuth 授权](#oauth-授权)
  - [财务单元 Treasury Unit](#财务单元-treasury-unit)
  - [地址管理](#地址管理)
  - [商户 / 用户 / Board](#商户--用户--board)
  - [币种 / 资金控制 / 白名单](#币种--资金控制--白名单)
  - [出金与归集](#出金与归集)
  - [任务审批](#任务审批)
  - [交易记录](#交易记录)
  - [回调处理](#回调处理)
- [回调验签](#回调验签)
- [错误处理](#错误处理)
- [环境地址](#环境地址)
- [相关链接](#相关链接)
- [License](#license)

---

## 环境要求

| 项 | 要求 |
|----|------|
| Ruby | >= 2.6（`cregis-cdk-openplatform.gemspec` 的 `required_ruby_version`） |
| 运行时依赖 | 无第三方 gem，仅标准库：`net/http`、`json`、`digest`、`openssl`、`securerandom` |
| 测试 | 标准库 `minitest`，完全离线（`rake test`） |
| 网络 | 可访问开放平台网关 `base_url`（本地 / SIT / 生产见 [环境地址](#环境地址)） |

---

## 安装

```bash
gem install cregis-cdk-openplatform
```

或在 `Gemfile` 中：

```ruby
gem 'cregis-cdk-openplatform', '~> 0.1'
```

```ruby
require 'cregis_cdk_openplatform'
```

- Gem 名称：`cregis-cdk-openplatform`
- Require 路径：`cregis_cdk_openplatform`
- 模块：`CregisCdk::OpenPlatform`（`CregisCdk::OpenPlatform::Client` / `SDK` 为 `CregisCdk::OpenPlatform::CregisCdkClient` 的兼容别名）

---

## 快速开始

完整流程：创建客户端 → 获取授权链接 → 查询单元账户 → 发起出金 → 提交审批任务。

```ruby
require 'cregis_cdk_openplatform'

client = CregisCdk::OpenPlatform::CregisCdkClient.new(
  base_url: 'http://127.0.0.1:1000', # 本地；SIT / 生产见「环境地址」
  app_id: '00000000-0000-4000-8000-000000000000',
  app_secret: 'your-app-secret'
)

# 1. 获取授权链接（Basic 签名），交给前端打开授权页
#    注意：当前网关把 permissions 序列化为 JSON，授权页却按逗号拆分，
#    传入非空数组会导致授权页初始化失败，因此这里省略 permissions（默认 ['read']）。
auth = client.get_authorization_url(
  state: 'state-123',
  callback: 'https://your-app.example/callback',
  token: 'your-user-token'
)
puts auth['authorizeUrl']
puts auth['expiresIn']

# 2. 授权完成后，授权页会返回 authorizationId；请在你的后端保存为 authorization_id
authorization_id = '11111111-1111-4111-8111-111111111111'
unit_id = 123

# 3. 查询金库单元账户（Resource 签名）
accounts = client.list_unit_account(authorization_id, unit_id)

# 4. 发起出金（Resource 签名，返回审批任务 task）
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

# 5. 任务签名后提交审批（Resource 签名）
#    submit_task 的响应通常没有 data，此时返回完整响应体 Hash
client.submit_task(
  authorization_id,
  task['taskId'],
  { confirmed: true, signatures: { 'signer-id' => ['signature-1'] } }
)
```

请求参数 Hash 使用接口定义的 camelCase 字段名，键可以是 Symbol 也可以是 String；响应统一返回「字符串键的 Hash / Array」。

---

## 配置

```ruby
client = CregisCdk::OpenPlatform::CregisCdkClient.new(
  base_url: 'https://custody-sit.cregis.ae/openplatform',
  app_id: '00000000-0000-4000-8000-000000000000',
  app_secret: 'your-app-secret',
  timeout: 30,                                # 请求超时，单位：秒，默认 30
  debug: false,                               # 是否输出调试日志，默认 false
  callback_timestamp_tolerance_ms: 300_000,   # 回调时间戳容忍窗口（毫秒），默认 5 分钟；设为 0 关闭重放窗口校验
  transport: nil                              # 可选：自定义 HTTP transport（测试用，见下文）
)
```

### 配置参数

| 配置项 | 必填 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `base_url` | 是 | - | 网关基础地址，例如 `https://custody-sit.cregis.ae/openplatform` |
| `app_id` | 是 | - | 应用 ID，必须是 UUID（校验规则与 Node SDK 一致） |
| `app_secret` | 是 | - | 应用密钥，不会出现在日志或 `config` 中 |
| `timeout` | 否 | `30` | 请求超时（**秒**）。Node SDK 使用毫秒，迁移时请注意单位 |
| `debug` | 否 | `false` | 输出请求 URL 与回调验签调试日志 |
| `callback_timestamp_tolerance_ms` | 否 | `300000` | 回调 `X-Timestamp`（毫秒）允许的时钟偏差；`0` 表示关闭窗口校验 |
| `transport` | 否 | `Transports::NetHttp` | 自定义 HTTP transport，接口见下文 |

说明：

- 也支持传入一个 Hash（包括 camelCase 字符串键，如 `'baseUrl'`、`'appId'`、`'appSecret'`、`'callbackTimestampToleranceMs'`）：
  ```ruby
  CregisCdk::OpenPlatform::CregisCdkClient.new(
    'baseUrl' => 'https://custody-sit.cregis.ae/openplatform',
    'appId' => '...',
    'appSecret' => '...'
  )
  ```
- 配置缺失或非法会抛出 `SDKError`，`code` 为 `CONFIG_MISSING_BASE_URL` / `CONFIG_MISSING_APP_ID` / `CONFIG_INVALID_APP_ID` / `CONFIG_MISSING_APP_SECRET`。
- `client.config` 返回不含 `app_secret` 的配置 Hash（`base_url` / `app_id` / `timeout` / `debug`）；`client.get_config` 为别名。
- `CregisCdk::OpenPlatform::SDK` 是 `Client` 的别名。

### 自定义 HTTP Transport

`Client` 支持注入 `transport`，无需真实网络即可做单元测试或替换 HTTP 实现。默认实现为 `CregisCdk::OpenPlatform::Transports::NetHttp`（基于标准库 `Net::HTTP`，支持 HTTPS 与超时）。Transport 需实现：

```ruby
# 返回对象需响应 #code（HTTP 状态，字符串或整数）和 #body（响应体字符串）
def request(method:, url:, headers: {}, body: nil, timeout: nil)
```

示例：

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

## 认证与签名

### 两类签名

SDK 自动计算，无需手动处理：

| 场景 | 签名串 | 使用接口 |
|------|--------|----------|
| Basic | `MD5(appSecret + appId + timestamp + nonce + MD5(sortedBusinessJSON))` | `get_authorization_url`、`register_merchant`（不传 `authorization_id`） |
| Resource | `MD5(appSecret + appId + authorizationId + timestamp + nonce + MD5(sortedBusinessJSON))` | 其他业务接口、`register_merchant` 传入 `authorization_id` 时 |

- `timestamp`：当前 Unix **秒**级时间戳。
- `nonce`：每次请求随机生成的 32 位字母数字字符串（`SecureRandom`）。
- 请求体固定为 `{"basic": {...}, "business": {...}}`。`basic` 包含 `appId`、`timestamp`、`nonce`、`signature`；Resource 签名额外包含 `authorizationId`。

### sortedBusinessJSON 规则

`business` 在计算 MD5 前会递归排序，并与 JavaScript `JSON.stringify` 保持一致的序列化格式：

- 对象 key 递归排序（与 JS `Array.prototype.sort` 的 UTF-16 码元顺序一致）；数组元素保持原有顺序，但数组中的对象同样会对 key 排序；
- 对象中值为 `nil` 的字段不参与签名（与 Node 丢弃 `null` / `undefined` 一致）；
- 数组内的 `nil` 会序列化为 `{}`（与 Node `sortKeys(null) -> {}` 一致）；
- 中文等 Unicode 字符不转义；数字格式与 JavaScript 一致（如 `100.0` 输出 `100`、`1e21` 输出 `1e+21`、`-0.0` 输出 `0`、`NaN` / `Infinity` 输出 `null`），确保与网关重新序列化后的签名一致。

### 请求体结构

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

Resource 签名的 `basic` 额外包含 `"authorizationId": "11111111-1111-4111-8111-111111111111"`；Basic 签名不包含 `authorizationId`。

### SDK 标识请求头

每个请求都会携带：

| Header | 值 |
| --- | --- |
| `Content-Type` | `application/json` |
| `User-Agent` | `cregis-cdk/openplatform-ruby/0.1.0 (ruby)` |
| `X-SDK-Name` | `cregis-cdk/openplatform-ruby` |
| `X-SDK-Version` | `0.1.0` |
| `X-SDK-Language` | `ruby` |

### 签名工具方法

`CregisCdk::OpenPlatform::Signature` 提供的工具方法（`calculate_*` / `build_*` 接受关键字参数，也接受单个 Hash，key 支持 snake_case 与 camelCase）：

```ruby
Signature = CregisCdk::OpenPlatform::Signature

Signature.md5('{}')
Signature.generate_nonce              # 32 位字母数字
Signature.generate_nonce(16)          # 指定长度
Signature.get_timestamp               # Unix 秒
Signature.valid_uuid?(value)
Signature.sort_keys(obj)              # 递归排序并剔除对象中的 nil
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

签名参考向量（与 Node SDK 测试一致）：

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

### 约定

- 所有接口均为 `POST`，路径相对于 `base_url`；`SDK` 会自动拼接 `/api/thirdparty/...`。
- 签名：除 `get_authorization_url` 与不传 `authorization_id` 的 `register_merchant` 使用 **Basic** 签名外，其余接口均使用 **Resource** 签名。
- 请求参数 Hash 的键可为 Symbol 或 String；请求字段名沿用接口的 camelCase，`options` / 查询类顶层字段额外兼容 snake_case（如 `page_size` / `pageSize`），SDK 会自动转换为接口字段名后再签名和发送（只提取接口定义的字段，其余忽略；嵌套业务对象请按接口字段名传入）。
- 响应统一为 `{ code, message, data, traceId }`：`code` 为 `0` 或 `200` 时返回 `data`（解包后的字符串键 Hash / Array）；若响应中没有 `data` 字段，则返回整个响应体 Hash；`data` 为 `null` 时返回 `nil`；其余 `code` 抛 `SDKError`。
- 分页响应保持接口原始结构（SDK 不做分页包装归一化）。
- `authorizationId` 通常来自授权页 / Web SDK 在用户授权后返回的 `authorizationId`；`POST /api/thirdparty/oauth/verify` 是 Custody 后台回调网关的内部接口，不是开发者接口，SDK 不提供对应方法。

### OAuth 授权

> 授权页语言由返回的 `authorizeUrl` 携带：网关按 `oauth/authorizeUrl` 请求头中的语言（`Accept-Language`，支持 `zh` / `en`）在授权地址上写入 `language` 参数，授权页自动按该语言展示与调用接口，无需额外传参。

| 方法 | HTTP 接口 | 签名 | 请求字段 | 返回 |
| --- | --- | --- | --- | --- |
| `get_authorization_url(params)` | `POST /api/thirdparty/oauth/authorizeUrl` | Basic | `state`、`callback`（可选）、`token`（可选）、`permissions`（可选，建议省略，见说明）；`redirectUri` 已废弃且不会发送 | `{ 'authorizeUrl' => ..., 'expiresIn' => ... }` |

> `permissions` 当前网关用 `JSON.stringify` 写入 URL，授权页却按逗号拆分，传入非空数组会导致授权页初始化失败；建议省略（授权页默认 `['read']`）。`callback` 为授权成功后的回调通知地址，`token` 为开发者自定义 token（回调时原样带回）。

### 财务单元 Treasury Unit

| 方法 | HTTP 接口 | 签名 | 请求字段 | 返回 |
| --- | --- | --- | --- | --- |
| `create_treasury_unit(authorization_id, request)` | `POST /api/thirdparty/treasury/create` | Resource | `unitName`, `businessScope`, `topology`, `coinIds`, `primaryManager`, `payoutManager`, `businessPurpose`, `primaryWhiteList`, `primaryAnycallRules`, `payinAnycallRules`, `payoutAnycallRules`, `autoSignUrl`, `thirdPartyEcode`, `remark` | 金库单元 Hash |
| `create_custom_unit(authorization_id, request)` | `POST /api/thirdparty/treasury/create-custom` | Resource | `unitName`, `topology`, `businessScope`, `isSmart`, `coinIds`, `customUnitDTOs`, `whitelistRules`, `fundControls`, `thirdPartyEcode`, `remark` | 金库单元 Hash |
| `list_treasury_units(authorization_id, options = {})` | `POST /api/thirdparty/treasury/list` | Resource | `pageSize`, `pageNum`, `sortFields` | 金库单元数组 |

### 地址管理

| 方法 | HTTP 接口 | 签名 | 请求字段 | 返回 |
| --- | --- | --- | --- | --- |
| `get_treasury_unit_address(authorization_id, request)` | `POST /api/thirdparty/treasury/address` | Resource | `unitId`, `accountType`, `pageSize`, `pageNum`, `coinId`, `network` | 分页地址数据 |
| `get_unit_address_by_account(authorization_id, cus_account_id, request = {})` | `POST /api/thirdparty/treasury/address-by-account/{cusAccountId}` | Resource | 路径参数 `cus_account_id`；请求字段 `unitId`, `accountType`, `pageSize`, `pageNum`, `coinId`, `network` | 分页地址数据 |
| `list_unit_account(authorization_id, unit_id)` | `POST /api/thirdparty/treasury/list-unit-account/{unitId}` | Resource | 路径参数 `unit_id` | 账户数组 |
| `create_unit_address(authorization_id, request)` | `POST /api/thirdparty/treasury/create-unit-address/{unitId}/{accountType}/{network}/{coinId}/{number}` | Resource | `unitId`, `accountType`, `network`, `coinId`, `number`（均为路径参数，逐段 URL 编码；请求体为空 `{}`） | 地址数组 |
| `create_unit_address_by_account(authorization_id, cus_account_id, number)` | `POST /api/thirdparty/treasury/create-unit-address-by-account/{cusAccountId}/{number}` | Resource | 路径参数 `cus_account_id`, `number` | 地址数组 |

### 商户 / 用户 / Board

| 方法 | HTTP 接口 | 签名 | 请求字段 | 返回 |
| --- | --- | --- | --- | --- |
| `register_merchant(request, authorization_id = nil)` | `POST /api/thirdparty/merchant/register` | Basic（未传 `authorization_id`）/ Resource（传入时） | `legalName`, `appId`, `alias`, `email`, `dbaName`, `jurisdiction`, `registrationNumber`, `dateOfIncorporation`, `taxId`, `entityType`, `networks`, `owner` | `{ 'ecode', 'vaultCode', 'authorizedId', 'alreadyExists', 'merchant' }` 等 |
| `add_user(authorization_id, request)` | `POST /api/thirdparty/user/add` | Resource | `email`, `password`, `publicKey`, `ecode`, `role` | 控制台用户 Hash |
| `init_board(authorization_id, request)` | `POST /api/thirdparty/board/init` | Resource | `guardians`, `threshold`, `lang`, `note` | Board Hash |
| `update_board(authorization_id, request)` | `POST /api/thirdparty/board/update` | Resource | `guardians`, `threshold`, `businessId`, `lang`, `note`, `validUntilTime` | 审计任务 Hash |

> `register_merchant` 传入可选的 `authorization_id` 后按 Resource 签名（`basic.authorizationId` 携带），网关会据此校验授权记录并确定归属。典型场景：把客户企业托管到该企业已开通的 **DEDICATED 企业 TEE** 环境——只需传该企业对应的 `authorization_id`。

### 币种 / 资金控制 / 白名单

| 方法 | HTTP 接口 | 签名 | 请求字段 | 返回 |
| --- | --- | --- | --- | --- |
| `add_coins(authorization_id, request)` | `POST /api/thirdparty/treasury/add-coins` | Resource | `treasuryUnitId`, `coinIds`, `accountFundControls`, `note` | 审计任务数组 |
| `update_fund_control(authorization_id, request)` | `POST /api/thirdparty/treasury/fund-control-update` | Resource | `cusAccountId`, `treasuryUnitId`, `businessId`, `fundControls`, `note` | 审计任务 Hash |
| `update_whitelist(authorization_id, request)` | `POST /api/thirdparty/treasury/whitelist-update` | Resource | `addItems`, `removeItems`, `treasuryUnitId`, `cusAccountId`, `allowListEnabled`, `businessId`, `lang`, `note` | 审计任务 Hash |

### 出金与归集

| 方法 | HTTP 接口 | 签名 | 请求字段 | 返回 |
| --- | --- | --- | --- | --- |
| `pooling(authorization_id, request)` | `POST /api/thirdparty/treasury/pooling` | Resource | `unitId`, `fromAccountId`, `address`, `amount`, `coinId`, `network`, `lang`, `note`, `includes`, `excludes` | 转出订单 Hash |
| `create_payout(authorization_id, request)` | `POST /api/thirdparty/treasury/payout` | Resource | `payTo`, `fromAccountId`, `unitId`, `coinId`, `network`, `fromAddress`, `orderId`, `operation`, `toCusAccountId`, `username`, `userId`, `note`, `lang`, `initiator`, `merchantType`, `travelRule` | 审计任务 Hash |
| `list_transfer_out_orders(authorization_id, options = {})` | `POST /api/thirdparty/treasury/transfer-out-orders` | Resource | `pageIndex`, `pageSize`, `sortFields`, `queryList` | 分页转出订单 |
| `list_transfer_in_orders(authorization_id, options = {})` | `POST /api/thirdparty/treasury/transfer-in-orders` | Resource | `pageIndex`, `pageSize`, `sortFields`, `queryList` | 分页转入订单 |

### 任务审批

| 方法 | HTTP 接口 | 签名 | 请求字段 | 返回 |
| --- | --- | --- | --- | --- |
| `submit_task(authorization_id, task_id, request)` | `POST /api/thirdparty/treasury/submit-task/{taskId}` | Resource | 路径参数 `task_id`；`signatures`, `confirmed` | 响应 `data`；无 `data` 时返回完整响应体 Hash |
| `list_tasks(authorization_id, options = {})` | `POST /api/thirdparty/treasury/tasks` | Resource | `pageNum`, `pageSize`, `businessId`, `taskType`, `taskId`, `state` | 分页审计任务 |
| `get_task_detail(authorization_id, query)` | `POST /api/thirdparty/task/detail` | Resource | `businessId`, `taskType` | 审计任务数组（无分页包装） |

### 交易记录

| 方法 | HTTP 接口 | 签名 | 请求字段 | 返回 |
| --- | --- | --- | --- | --- |
| `list_activities(authorization_id, options = {})` | `POST /api/thirdparty/treasury/activities` | Resource | `pageIndex`, `pageSize`, `sortFields`, `queryList` | 分页活动记录 |
| `list_fund_records(authorization_id, options = {})` | `POST /api/thirdparty/treasury/fund-records` | Resource | `pageIndex`, `pageSize`, `sortFields`, `queryList` | 分页账户资金记录 |
| `list_unit_fund_records(authorization_id, options = {})` | `POST /api/thirdparty/treasury/unit-fund-records` | Resource | `pageIndex`, `pageSize`, `sortFields`, `queryList` | 分页单元资金记录 |

### 回调处理

| 方法 | HTTP 接口 | 签名 | 请求字段 | 返回 |
| --- | --- | --- | --- | --- |
| `on_callback(headers, body) { \|payload, event\| ... }` | - | - | 回调验签，见 [回调验签](#回调验签) | 回调 block 的返回值 |

### 请求示例

```ruby
authorization_id = '11111111-1111-4111-8111-111111111111'

# 查询金库单元列表（options 支持 snake_case）
units = client.list_treasury_units(authorization_id, page_size: 20, page_num: 1)

# 给金库加币种
tasks = client.add_coins(
  authorization_id,
  {
    treasuryUnitId: 123,
    coinIds: [{ coinId: 'CLCC', network: 'ethereum-sepolia' }],
    note: 'add CLCC'
  }
)

# 创建出金单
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

# 列出任务
tasks = client.list_tasks(authorization_id, page_num: 1, page_size: 20, task_type: 'orders')

# 提交任务
client.submit_task(
  authorization_id,
  task['taskId'],
  { confirmed: true, signatures: { 'signer-id' => ['signature-1'] } }
)
```

---

## 回调验签

回调签名算法（与 Node SDK `callback.service.ts` 一致）：

```
无 event：HMAC-SHA256(appSecret, appId + "." + timestamp + "." + md5(sortedJSON(data)))
有 event：HMAC-SHA256(appSecret, appId + "." + event + "." + timestamp + "." + md5(sortedJSON(data)))
```

- `timestamp`：Unix **毫秒**时间戳字符串（请求头 `X-Timestamp`）。
- `event`：请求头 `X-Event`，仅全局事件回调存在；不存在或为空字符串时签名不包含 `event` 段。
- `data`：回调请求体（解析后的 JSON），参与签名，可检测请求体篡改；其 key 递归排序后做 MD5（注意：这里 `null` 值会保留参与序列化，`null` 数组元素也保留为 `null`，与请求签名 `sortKeys` 的丢弃规则不同，和 Node 实现一致）。
- `signature`：请求头 `X-Signature`，可带 `sha256=` 前缀，SDK 会自动去掉前缀后比较。

### 使用 `Client#on_callback`

```ruby
require 'json'

# Web 框架示例（以 Rack / Sinatra 为例）
raw_body = request.body.read
body = JSON.parse(raw_body)

begin
  client.on_callback(request.env, body) do |payload, event|
    # payload 为解析后的 Hash（字符串键），event 为 X-Event，可能为 nil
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

`on_callback` 支持三种调用方式：

```ruby
client.on_callback(headers, body) { |payload, event| ... }
client.on_callback(headers: headers, body: body) { |payload, event| ... }
client.on_callback({ headers: headers, body: body }) { |payload, event| ... }
```

校验顺序（与 Node SDK 一致）：

1. 必需请求头 `X-Signature`、`X-Timestamp`、`X-App-Id` 缺失 → `SIGNATURE_INVALID`；
2. `X-App-Id` 必须等于配置的 `app_id`；
3. `callback_timestamp_tolerance_ms > 0` 时，`X-Timestamp` 与当前时间差必须在容忍窗口内（默认 5 分钟）；
4. HMAC-SHA256 签名必须校验通过（包括请求体 `data`）；
5. 全部通过后调用 block，参数为 `(payload, event)`，其返回值作为 `on_callback` 的返回值；缺少 block 会抛出 `ArgumentError`。

说明：

- **不要在验签前修改解析后的 body**（如做类型转换、删除空字段、trim 字符串等），否则签名会不匹配；应使用原始 JSON 解析结果。
- `headers` 可以是普通 Hash（键大小写不敏感），也兼容 Rack `request.env` 的 `HTTP_X_SIGNATURE` / `HTTP_X_TIMESTAMP` / `HTTP_X_APP_ID` / `HTTP_X_EVENT` 形式；数组形式的 header 取首个值。
- 验签失败抛出 `SDKError`，`code == 'SIGNATURE_INVALID'`。

### 直接使用 `CallbackService`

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

`verify_signature` 使用常量时间比较；`data` 省略时签名不追加摘要段。`on_callback` 额外负责 `X-App-Id` 绑定与时间窗防重放，生产环境建议直接使用 `on_callback`。

---

## 错误处理

所有 SDK 异常均为 `CregisCdk::OpenPlatform::SDKError < StandardError`。

```ruby
begin
  client.pooling(authorization_id, pooling_request)
rescue CregisCdk::OpenPlatform::SDKError => e
  puts e.code            # 错误码（SDKErrorCode 常量或原始数字）
  puts e.error_code      # e.code 的别名
  puts e.http_status     # HTTP 状态码（可能为 nil；网络错误为 0）
  puts e.trace_id        # 网关 traceId（可能存在）
  puts e.api_code        # 网关 / 托管业务原始码（数字，可能 nil）
  puts e.api_constant    # 托管业务符号名，如 'BOARD_NOT_EXIST'（可能 nil；e.constant 为别名）
  puts e.api_meaning     # 托管业务英文含义（可能 nil）
  puts e.category        # 'VALIDATION' | 'AUTH' | 'STATE' | 'CAPACITY' | 'INFRA'（可能 nil）
  puts e.is_retryable    # 是否可重试（也可用 e.retryable?）
  puts e.details         # 额外信息：{ 'traceId' => ..., 'apiCode' => ... }
  puts e.message
  puts e.to_h            # 结构化 Hash（e.to_json 可序列化为 JSON）
end
```

HTTP / 传输层错误的判定：

- 2xx 且响应体为 `{ code, message, data, traceId }` 且 `code` 为 `0` 或 `200`：返回 `data`（无 `data` 字段时返回整个响应体，`data` 为 `null` 时返回 `nil`）。
- 2xx 但响应不是合法 JSON → `API_ERROR`（`Invalid JSON response: ...`）；缺少 `code` 字段 → `API_ERROR`（`Invalid API response: missing code`）。
- 非 2xx 且响应体含 `code` → 按业务码映射；否则按 HTTP 状态映射（`>= 500` → `API_SERVER_ERROR`，其余 → `API_ERROR`，消息为状态说明）。
- 超时 → `HTTP_TIMEOUT`（`http_status` 为 `0`）；其他网络异常 → `HTTP_NETWORK_ERROR`（`http_status` 为 `0`）。

`e.is_retryable` / `e.retryable?`：超时 / 网络错误、HTTP 5xx 以及无 HTTP 状态时按 `RETRYABLE_CODES` 判定；托管业务码以注册表 `retryable` 为准（多数业务错误不可重试，`INFRA` 类可重试）。

### 错误码分类

`CregisCdk::OpenPlatform::SDKErrorCode` 常量：

| 分类 | 常量 |
| --- | --- |
| 配置 | `CONFIG_MISSING_BASE_URL`, `CONFIG_MISSING_APP_ID`, `CONFIG_MISSING_APP_SECRET`, `CONFIG_INVALID_APP_ID` |
| Token | `TOKEN_NOT_FOUND`, `TOKEN_EXPIRED`, `TOKEN_REFRESH_FAILED` |
| 签名 | `SIGNATURE_INVALID`, `SIGNATURE_TIMESTAMP_INVALID`, `SIGNATURE_NONCE_MISSING` |
| HTTP / 网络 | `HTTP_REQUEST_FAILED`, `HTTP_TIMEOUT`, `HTTP_NETWORK_ERROR` |
| API 网关 | `API_ERROR`, `API_UNAUTHORIZED`, `API_FORBIDDEN`, `API_NOT_FOUND`, `API_CONFLICT`, `API_RATE_LIMITED`, `API_SERVER_ERROR` |
| 参数校验 | `VALIDATION_ERROR`, `VALIDATION_MISSING_REQUIRED`, `VALIDATION_INVALID_FORMAT` |
| 托管业务 | `CUSTODY_VALIDATION_ERROR`, `CUSTODY_STATE_ERROR`, `CUSTODY_RESOURCE_NOT_EXISTS`, `CUSTODY_INSUFFICIENT_FUNDS`, `CUSTODY_BUSINESS_ERROR` |

### 网关码映射

网关码映射摘要（与 Node SDK 一致）：

| API 业务码 | SDK `code` |
| --- | --- |
| `40001` | `VALIDATION_MISSING_REQUIRED` |
| `40002` | `VALIDATION_INVALID_FORMAT` |
| `40101`–`40107` | `API_UNAUTHORIZED` |
| `40301` | `API_FORBIDDEN` |
| `40401` | `API_NOT_FOUND` |
| `40901`, `40902` | `API_CONFLICT` |
| `42901` | `API_RATE_LIMITED` |
| `500`, `50001`, `50301` | `API_SERVER_ERROR` |
| 其他 `40000..49999` | `API_ERROR`（消息带 `[code]`） |
| 其他 | `API_ERROR` |

### 托管业务码映射

托管业务码（`CregisCdk::OpenPlatform::CUSTODY_ERROR_INFO` 共 35 个，包含 `constant` / `meaning` / `meaning_zh` / `category` / `retryable`）：

| 托管业务码 | SDK `code` |
| --- | --- |
| `400103 THIRD_PARTY_RESOURCE_KEY_NOT_EXISTS` | `CUSTODY_RESOURCE_NOT_EXISTS` |
| `300004 ACCOUNT_BALANCE_NOT_ENOUGH`、`400440 ADDRESS_BALANCE_NOT_ENOUGH` | `CUSTODY_INSUFFICIENT_FUNDS` |
| `category == 'VALIDATION'` 的托管码（如 `400216 NETWORK_NOT_SUPPORT`） | `CUSTODY_VALIDATION_ERROR` |
| `category == 'STATE'` 的托管码（如 `400030 BOARD_NOT_EXIST`） | `CUSTODY_STATE_ERROR` |
| 其他托管码（`AUTH` / `CAPACITY` / `INFRA`） | `CUSTODY_BUSINESS_ERROR` |

同时保留原始信息：

- `error.api_code`：原始数字业务码；
- `error.api_constant`（别名 `error.constant`）：符号名，如 `BOARD_NOT_EXIST`；
- `error.api_meaning`：英文说明；`CregisCdk::OpenPlatform::CUSTODY_ERROR_INFO[code].meaning_zh` 为中文说明；
- `error.category`：`VALIDATION` / `AUTH` / `STATE` / `CAPACITY` / `INFRA`；
- `error.is_retryable`：托管码按注册表 `retryable` 标记。

辅助方法：

```ruby
CregisCdk::OpenPlatform.custody_error?(error)        # 是否为托管业务码错误
CregisCdk::OpenPlatform.retryable_error?(error)      # 是否可重试
CregisCdk::OpenPlatform.custody_error_info(400030)   # => CustodyErrorInfo 或 nil
CregisCdk::OpenPlatform::CUSTODY_ERROR_INFO[400030]
CregisCdk::OpenPlatform::CustodyErrorCode            # 托管业务码常量（如 BOARD_NOT_EXIST = 400030）
CregisCdk::OpenPlatform::ERROR_CODE_MESSAGES[code]   # 每个 SDKErrorCode 的可读消息（ErrorCodeMessages 为别名）
```

重试示例：

```ruby
begin
  client.create_payout(authorization_id, request)
rescue CregisCdk::OpenPlatform::SDKError => e
  if CregisCdk::OpenPlatform.retryable_error?(e)
    # 指数退避重试（网络超时、5xx、可重试的 INFRA 类托管错误等）
    retry_with_backoff
  elsif CregisCdk::OpenPlatform.custody_error?(e)
    # 业务错误（如 BOARD_NOT_EXIST / 余额不足），修正参数后再调用
    warn "custody error #{e.api_code} #{e.api_constant}: #{e.message}"
  else
    raise
  end
end
```

注意：托管码的 `is_retryable` 以注册表为准（例如 `400441 ADDRESS_BALANCE_CHECK_FAILED` 为 `true`，`400030 BOARD_NOT_EXIST` 为 `false`）；其余错误沿用了 Node SDK 的判定规则。

---

## 环境地址

| 环境 | `base_url` |
|------|------------|
| 本地 | `http://127.0.0.1:1000` |
| SIT 沙箱 | `https://custody-sit.cregis.ae/openplatform` |
| Keyfort 沙箱 | `https://custody.cregis.ae/openplatform` |
| Keyfort 生产 | `https://keyfort.cregis.com/openplatform` |

SDK 会自行拼接 `/api/thirdparty/...` 路径；`base_url` 末尾带不带斜杠都可以（会自动归一化）。

---

## 相关链接

| 资源 | 链接 |
|------|------|
| 官网 | <https://cregis-cdk.github.io> |
| GitHub 组织 | <https://github.com/cregis-cdk> |
| Ruby SDK | <https://github.com/cregis-cdk/openplatform-ruby> |
| Node.js SDK | <https://github.com/cregis-cdk/openplatform-node> |
| Java SDK | <https://github.com/cregis-cdk/openplatform-java> |
| Python SDK | <https://github.com/cregis-cdk/openplatform-python> |
| Go SDK | <https://github.com/cregis-cdk/openplatform-go> |
| Rust SDK | <https://github.com/cregis-cdk/openplatform-rust> |
| PHP SDK | <https://github.com/cregis-cdk/openplatform-php> |
| Web SDK | <https://github.com/cregis-cdk/openplatform-webkit> |
| 问题反馈 | <https://github.com/cregis-cdk/openplatform-ruby/issues> |

本地离线测试（基于标准库 `minitest`，无需网络）：

```bash
rake test
# 或单独运行
ruby -Ilib:test test/signature_test.rb
```

CI（`.github/workflows/ci.yml`）在 Ruby 2.6 – 3.3 上执行 `rake test`。

---

## License

MIT License，详见 [LICENSE](LICENSE)。
