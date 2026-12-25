# Cregis OpenPlatform Ruby SDK

Cregis Custody OpenPlatform 的官方 Ruby SDK。覆盖签名算法、HTTP 客户端、统一错误模型、回调验签，以及全部 26 个第三方业务接口。

- Gem 名称：`cregis-cdk-openplatform`
- Require 路径：`cregis_cdk_openplatform`
- 模块：`CregisCdk::OpenPlatform`
- 零运行时依赖（仅使用 Ruby 标准库：`net/http`、`json`、`digest`、`openssl`、`securerandom`）
- 支持 Ruby >= 2.6

## 目录

- [安装](#安装)
- [快速开始](#快速开始)
- [配置](#配置)
- [签名机制](#签名机制)
- [API 参考](#api-参考)
- [回调验签](#回调验签)
- [错误处理](#错误处理)
- [自定义 Transport（测试）](#自定义-transport测试)
- [运行测试](#运行测试)
- [与 Node / Java SDK 的差异](#与-node--java-sdk-的差异)
- [License](#license)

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

## 快速开始

```ruby
require 'cregis_cdk_openplatform'

client = CregisCdk::OpenPlatform::Client.new(
  base_url: 'https://custody-sit.cregis.ae/openplatform',
  app_id: '00000000-0000-4000-8000-000000000000',
  app_secret: 'your-app-secret'
)

# 1. 获取授权链接（Basic 签名）
auth = client.get_authorization_url(
  permissions: %w[read write],
  state: 'state-123',
  callback: 'https://your-app.example/callback',
  token: 'your-token'
)
puts auth['authorizeUrl']

# 2. 使用授权记录创建金库单元（Resource 签名）
unit = client.create_treasury_unit(
  '11111111-1111-4111-8111-111111111111',
  {
    unitName: 'Treasury Unit 1',
    businessScope: 'DEDICATED_ACCOUNT',
    topology: 'ORBIT',
    coinIds: [{ coinId: 'CLCC', network: 'ethereum-sepolia' }],
    primaryManager: [
      {
        coinId: 'CLCC',
        fundControlRules: [
          {
            guardians: ['user-1'],
            threshold: '1',
            perTransferLimit: '1000000',
            dailyTransferLimit: '10000000'
          }
        ]
      }
    ],
    payoutManager: []
  }
)
```

请求参数 Hash 使用接口定义的 camelCase 字段名，键可以是 Symbol 也可以字符串；响应统一返回「字符串键的 Hash / Array」。

## 配置

```ruby
client = CregisCdk::OpenPlatform::Client.new(
  base_url: 'https://custody-sit.cregis.ae/openplatform',
  app_id: '00000000-0000-4000-8000-000000000000',
  app_secret: 'your-app-secret',
  timeout: 30,                                # 请求超时，单位：秒，默认 30
  debug: false,                               # 是否输出调试日志，默认 false
  callback_timestamp_tolerance_ms: 300_000,   # 回调时间戳容忍窗口（毫秒），默认 5 分钟；设为 0 关闭重放窗口校验
  transport: nil                              # 可选：自定义 HTTP transport（测试用，见下文）
)
```

配置项：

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

- 也支持传入一个 Hash（包括 camelCase 字符串键，如 `'baseUrl'`、`'appId'`）：
  ```ruby
  CregisCdk::OpenPlatform::Client.new(
    'baseUrl' => 'https://custody-sit.cregis.ae/openplatform',
    'appId' => '...',
    'appSecret' => '...'
  )
  ```
- 配置缺失或非法会抛出 `SDKError`，`code` 为 `CONFIG_MISSING_BASE_URL` / `CONFIG_MISSING_APP_ID` / `CONFIG_INVALID_APP_ID` / `CONFIG_MISSING_APP_SECRET`。
- `client.config` 返回不含 `app_secret` 的配置 Hash。
- `CregisCdk::OpenPlatform::SDK` 是 `Client` 的别名。

## 签名机制

签名算法与 Node SDK `src/core/signature.ts`、Java SDK `Signer` 完全一致。

### 1. Basic 签名（`/oauth/*` 等）

```
signature = MD5(appSecret + appId + timestamp + nonce + MD5(sortedBusinessJSON))
```

### 2. Resource 签名（`/third-party/*`）

```
signature = MD5(appSecret + appId + authorizationId + timestamp + nonce + MD5(sortedBusinessJSON))
```

### 3. 参数与请求体

- `timestamp`：当前 Unix **秒级**时间戳。
- `nonce`：32 位随机字母数字字符串（`SecureRandom`）。
- `sortedBusinessJSON`：对 `business` 对象递归按 key 排序后的紧凑 JSON：
  - 对象 key 递归升序排序；数组元素保持原有顺序，但数组中的对象同样会对 key 排序；
  - 对象中值为 `nil` 的字段不参与签名（与 Node 丢弃 `null`/`undefined` 一致）；
  - 数组内的 `nil` 会序列化为 `{}`（与 Node `sortKeys(null) -> {}` 一致）；
  - 中文等 Unicode 字符不转义；字符串转义、数字格式与 JavaScript `JSON.stringify` 保持一致
    （例如 `100.0` 输出 `100`、`1e21` 输出 `1e+21`、`-0.0` 输出 `0`），确保与网关重新序列化后的签名一致。
- 请求体格式固定为：

```json
{
  "basic": {
    "appId": "00000000-0000-4000-8000-000000000000",
    "timestamp": 1742947200,
    "nonce": "abc123def456...",
    "signature": "ef2f001fc1afbd56b4008bef79bda694",
    "authorizationId": "11111111-1111-4111-8111-111111111111"
  },
  "business": { }
}
```

Basic 签名不包含 `authorizationId`。

### 4. SDK 标识请求头

每个请求都会携带：

| Header | 值 |
| --- | --- |
| `Content-Type` | `application/json` |
| `User-Agent` | `cregis-cdk/openplatform-ruby/0.1.0 (ruby)` |
| `X-SDK-Name` | `cregis-cdk/openplatform-ruby` |
| `X-SDK-Version` | `0.1.0` |
| `X-SDK-Language` | `ruby` |

### 5. 签名工具方法

```ruby
Signature = CregisCdk::OpenPlatform::Signature

Signature.md5('{}')
Signature.generate_nonce              # 32 位字母数字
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

## API 参考

通用约定：

- 除 `get_authorization_url` 以及不传 `authorization_id` 的 `register_merchant` 使用 **Basic** 签名外，其余接口均使用 **Resource** 签名。
- 响应统一为 `{ code, message, data, traceId }`：`code` 为 `0` 或 `200` 时返回 `data`（解包后的字符串键 Hash / Array）；若响应中没有 `data` 字段，则返回整个响应体 Hash；`data` 为 `null` 时返回 `nil`；其余 `code` 抛 `SDKError`。
- `request` / `options` 均为 Ruby Hash，字段名沿用接口的 camelCase 命名，键可为 Symbol 或 String。
- `options` 与查询类字段额外兼容 snake_case（如 `page_size` / `pageSize`），SDK 会自动转换为接口字段名后再签名和发送。
- `submit_task` 的响应通常没有 `data`，此时返回完整响应体 Hash（见下方说明）。

### 方法与接口清单（共 26 个）

| 方法 | HTTP 接口 | 签名 | 参数 / 请求字段 | 返回 |
| --- | --- | --- | --- | --- |
| `get_authorization_url(params)` | `POST /api/thirdparty/oauth/authorizeUrl` | Basic | `permissions`, `state`, `callback`(可选), `token`(可选)；`redirectUri` 已废弃且不会发送 | `{ 'authorizeUrl' => ..., 'expiresIn' => ... }` |
| `create_treasury_unit(authorization_id, request)` | `POST /api/thirdparty/treasury/create` | Resource | `unitName`, `businessScope`, `topology`, `coinIds`, `primaryManager`, `payoutManager`, `businessPurpose`, `primaryWhiteList`, `primaryAnycallRules`, `payinAnycallRules`, `payoutAnycallRules`, `autoSignUrl`, `thirdPartyEcode`, `remark` | 金库单元 Hash |
| `create_custom_unit(authorization_id, request)` | `POST /api/thirdparty/treasury/create-custom` | Resource | `unitName`, `topology`, `businessScope`, `isSmart`, `coinIds`, `customUnitDTOs`, `whitelistRules`, `fundControls`, `thirdPartyEcode`, `remark` | 金库单元 Hash |
| `list_treasury_units(authorization_id, options = {})` | `POST /api/thirdparty/treasury/list` | Resource | `pageSize`, `pageNum`, `sortFields` | 金库单元数组 |
| `get_treasury_unit_address(authorization_id, request)` | `POST /api/thirdparty/treasury/address` | Resource | `unitId`, `accountType`, `pageSize`, `pageNum`, `coinId`, `network` | 分页地址数据 |
| `get_unit_address_by_account(authorization_id, cus_account_id, request = {})` | `POST /api/thirdparty/treasury/address-by-account/{cusAccountId}` | Resource | 路径参数 `cus_account_id`；请求字段同地址查询 | 分页地址数据 |
| `pooling(authorization_id, request)` | `POST /api/thirdparty/treasury/pooling` | Resource | `unitId`, `fromAccountId`, `address`, `amount`, `coinId`, `network`, `lang`, `note`, `includes`, `excludes` | 转出订单 Hash |
| `list_unit_account(authorization_id, unit_id)` | `POST /api/thirdparty/treasury/list-unit-account/{unitId}` | Resource | 路径参数 `unit_id` | 账户数组 |
| `create_unit_address(authorization_id, request)` | `POST /api/thirdparty/treasury/create-unit-address/{unitId}/{accountType}/{network}/{coinId}/{number}` | Resource | `unitId`, `accountType`, `network`, `coinId`, `number`（均为路径参数，自动 URL 编码） | 地址数组 |
| `create_unit_address_by_account(authorization_id, cus_account_id, number)` | `POST /api/thirdparty/treasury/create-unit-address-by-account/{cusAccountId}/{number}` | Resource | 路径参数 `cus_account_id`, `number` | 地址数组 |
| `register_merchant(request, authorization_id = nil)` | `POST /api/thirdparty/merchant/register` | Basic（未传 `authorization_id`）/ Resource（传入时） | `legalName`, `appId`, `alias`, `email`, `dbaName`, `jurisdiction`, `registrationNumber`, `dateOfIncorporation`, `taxId`, `entityType`, `networks`, `owner` | `{ 'ecode', 'vaultCode', 'authorizedId', 'alreadyExists', 'merchant' }` |
| `add_user(authorization_id, request)` | `POST /api/thirdparty/user/add` | Resource | `email`, `password`, `publicKey`, `ecode`, `role` | 控制台用户 Hash |
| `init_board(authorization_id, request)` | `POST /api/thirdparty/board/init` | Resource | `guardians`, `threshold`, `lang`, `note` | Board Hash |
| `update_board(authorization_id, request)` | `POST /api/thirdparty/board/update` | Resource | `guardians`, `threshold`, `businessId`, `lang`, `note`, `validUntilTime` | 审计任务 Hash |
| `add_coins(authorization_id, request)` | `POST /api/thirdparty/treasury/add-coins` | Resource | `treasuryUnitId`, `coinIds`, `accountFundControls`, `note` | 审计任务数组 |
| `update_fund_control(authorization_id, request)` | `POST /api/thirdparty/treasury/fund-control-update` | Resource | `cusAccountId`, `treasuryUnitId`, `businessId`, `fundControls`, `note` | 审计任务 Hash |
| `update_whitelist(authorization_id, request)` | `POST /api/thirdparty/treasury/whitelist-update` | Resource | `addItems`, `removeItems`, `treasuryUnitId`, `cusAccountId`, `allowListEnabled`, `businessId`, `lang`, `note` | 审计任务 Hash |
| `create_payout(authorization_id, request)` | `POST /api/thirdparty/treasury/payout` | Resource | `payTo`, `fromAccountId`, `unitId`, `coinId`, `network`, `fromAddress`, `orderId`, `operation`, `toCusAccountId`, `username`, `userId`, `note`, `lang`, `initiator`, `merchantType`, `travelRule` | 审计任务 Hash |
| `list_transfer_out_orders(authorization_id, options = {})` | `POST /api/thirdparty/treasury/transfer-out-orders` | Resource | `pageIndex`, `pageSize`, `sortFields`, `queryList` | 分页转出订单 |
| `list_transfer_in_orders(authorization_id, options = {})` | `POST /api/thirdparty/treasury/transfer-in-orders` | Resource | `pageIndex`, `pageSize`, `sortFields`, `queryList` | 分页转入订单 |
| `submit_task(authorization_id, task_id, request)` | `POST /api/thirdparty/treasury/submit-task/{taskId}` | Resource | 路径参数 `task_id`；`signatures`, `confirmed` | 响应 `data`；无 `data` 时返回完整响应体 |
| `list_tasks(authorization_id, options = {})` | `POST /api/thirdparty/treasury/tasks` | Resource | `pageNum`, `pageSize`, `businessId`, `taskType`, `taskId`, `state` | 分页审计任务 |
| `get_task_detail(authorization_id, query)` | `POST /api/thirdparty/task/detail` | Resource | `businessId`, `taskType` | 审计任务数组（无分页包装） |
| `list_activities(authorization_id, options = {})` | `POST /api/thirdparty/treasury/activities` | Resource | `pageIndex`, `pageSize`, `sortFields`, `queryList` | 分页活动记录 |
| `list_fund_records(authorization_id, options = {})` | `POST /api/thirdparty/treasury/fund-records` | Resource | `pageIndex`, `pageSize`, `sortFields`, `queryList` | 分页账户资金记录 |
| `list_unit_fund_records(authorization_id, options = {})` | `POST /api/thirdparty/treasury/unit-fund-records` | Resource | `pageIndex`, `pageSize`, `sortFields`, `queryList` | 分页单元资金记录 |
| `on_callback(headers, body) { \|payload, event\| ... }` | - | - | 回调验签，见下节 | 回调 block 的返回值 |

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

# 获取任务列表的分页响应：假设业务方拿到分页结构
# { 'records' => [...], 'total' => 1, 'current' => 1, 'size' => 20 }

# 提交任务
client.submit_task(
  authorization_id,
  task['taskId'],
  { confirmed: true, signatures: { 'signer-id' => ['signature-1'] } }
)
```

## 回调验签

回调签名算法（与 Node SDK `callback.service.ts` 一致）：

```
signData  = appId + "." + [event + "."] + timestamp + "." + md5(sortedJSON(data))
signature = HMAC-SHA256(appSecret, signData)  # hex
```

- `timestamp`：Unix **毫秒**时间戳字符串（请求头 `X-Timestamp`）。
- `event`：请求头 `X-Event`，仅全局事件回调存在；不存在时签名不包含 `event` 段。
- `data`：回调请求体（解析后的 JSON），参与签名，可检测请求体篡改；其 key 递归排序后做 MD5（注意：这里 `null` 值会保留参与序列化，与签名算法的 `sortKeys` 丢弃规则不同，和 Node 实现一致）。
- `signature`：请求头 `X-Signature`，可带 `sha256=` 前缀，SDK 会自动去掉前缀后比较。

### 推荐用法：`Client#on_callback`

```ruby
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

校验顺序与 Node SDK 一致：

1. 必需请求头 `X-Signature`、`X-Timestamp`、`X-App-Id` 缺失 → `SIGNATURE_INVALID`；
2. `X-App-Id` 必须等于配置的 `app_id`；
3. `callback_timestamp_tolerance_ms > 0` 时，`X-Timestamp` 与当前时间差必须在容忍窗口内（默认 5 分钟）；
4. HMAC-SHA256 签名必须校验通过（包括请求体 `data`）。

说明：

- **不要在验签前修改解析后的 body**（如做类型转换、删除空字段、trim 字符串等），否则签名会不匹配；应使用原始 JSON 解析结果。
- `headers` 可以是普通 Hash（键大小写不敏感），也兼容 Rack `request.env` 的 `HTTP_X_SIGNATURE` / `HTTP_X_TIMESTAMP` / `HTTP_X_APP_ID` / `HTTP_X_EVENT` 形式。
- 验签失败抛出 `SDKError`，`code == 'SIGNATURE_INVALID'`。

### 仅使用回调验签服务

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

## 错误处理

所有 SDK 异常均为 `CregisCdk::OpenPlatform::SDKError < StandardError`。

```ruby
begin
  client.pooling(authorization_id, pooling_request)
rescue CregisCdk::OpenPlatform::SDKError => e
  puts e.code            # 错误码（SDKErrorCode 常量或原始数字）
  puts e.error_code      # e.code 的别名
  puts e.http_status     # HTTP 状态码（可能存在）
  puts e.trace_id        # 网关 traceId（可能存在）
  puts e.api_code        # 网关/托管业务原始码（数字，可能 nil）
  puts e.api_constant    # 托管业务符号名，如 'BOARD_NOT_EXIST'（可能 nil）
  puts e.api_meaning     # 英文含义（可能 nil）
  puts e.category        # 'VALIDATION' | 'AUTH' | 'STATE' | 'CAPACITY' | 'INFRA'（可能 nil）
  puts e.is_retryable    # 是否可重试（也可用 e.retryable?）
  puts e.details         # 额外信息：{ 'traceId' => ..., 'apiCode' => ... }
  puts e.message
end
```

### 错误码分类

`SDKErrorCode` 常量：

| 分类 | 常量 |
| --- | --- |
| 配置 | `CONFIG_MISSING_BASE_URL`, `CONFIG_MISSING_APP_ID`, `CONFIG_MISSING_APP_SECRET`, `CONFIG_INVALID_APP_ID` |
| Token | `TOKEN_NOT_FOUND`, `TOKEN_EXPIRED`, `TOKEN_REFRESH_FAILED` |
| 签名 | `SIGNATURE_INVALID`, `SIGNATURE_TIMESTAMP_INVALID`, `SIGNATURE_NONCE_MISSING` |
| HTTP / 网络 | `HTTP_REQUEST_FAILED`, `HTTP_TIMEOUT`, `HTTP_NETWORK_ERROR` |
| API 网关 | `API_ERROR`, `API_UNAUTHORIZED`, `API_FORBIDDEN`, `API_NOT_FOUND`, `API_CONFLICT`, `API_RATE_LIMITED`, `API_SERVER_ERROR` |
| 参数校验 | `VALIDATION_ERROR`, `VALIDATION_MISSING_REQUIRED`, `VALIDATION_INVALID_FORMAT` |
| 托管业务 | `CUSTODY_VALIDATION_ERROR`, `CUSTODY_STATE_ERROR`, `CUSTODY_RESOURCE_NOT_EXISTS`, `CUSTODY_INSUFFICIENT_FUNDS`, `CUSTODY_BUSINESS_ERROR` |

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

托管业务码（`CUSTODY_ERROR_INFO` 共 35 个，包含 `constant` / `meaning` / `meaning_zh` / `category` / `retryable`）：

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
- `error.is_retryable`：托管码按注册表 `retryable` 标记（多数业务错误不可重试，`INFRA` 类可重试）；普通错误按 HTTP 状态 / 错误码判断。

辅助方法：

```ruby
CregisCdk::OpenPlatform.custody_error?(error)        # 是否为托管业务码错误
CregisCdk::OpenPlatform.retryable_error?(error)     # 是否可重试
CregisCdk::OpenPlatform.custody_error_info(400030)  # => CustodyErrorInfo 或 nil
CregisCdk::OpenPlatform::CUSTODY_ERROR_INFO[400030]
CregisCdk::OpenPlatform::ERROR_CODE_MESSAGES[code]  # 每个 SDKErrorCode 的可读消息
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

## 自定义 Transport（测试）

`Client` 支持注入 `transport`，无需真实网络即可做单元测试或替换 HTTP 实现。Transport 需实现：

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
client = CregisCdk::OpenPlatform::Client.new(
  base_url: 'https://example.test/openplatform',
  app_id: '00000000-0000-4000-8000-000000000000',
  app_secret: 'test-secret',
  transport: transport
)

result = client.get_authorization_url(permissions: ['read'], state: 's')
# => { "ok" => true }
```

默认实现为 `CregisCdk::OpenPlatform::Transports::NetHttp`（基于标准库 `Net::HTTP`，支持 HTTPS 与超时）。

## 运行测试

测试基于 Ruby 标准库 `minitest`，完全离线运行（签名黄金向量、排序、回调验签、错误映射、mock transport 覆盖全部接口）。

```bash
rake test
# 或单独运行
ruby -Ilib:test test/signature_test.rb
# 或一次运行全部
ruby -Ilib:test -e 'Dir["test/**/*_test.rb"].sort.each { |f| require File.expand_path(f) }'
```

GitHub Actions 配置见 `.github/workflows/ci.yml`（`ruby/setup-ruby`，Ruby 2.6 – 3.3）。

## 与 Node / Java SDK 的差异

SDK 行为与 Node SDK 保持一致，以下为 Ruby 实现的显式差异或约定：

1. **超时单位**：`timeout` 为秒（默认 30）；Node SDK 使用毫秒（默认 30000）。
2. **响应形态**：全部返回字符串键的 Hash / Array（未引入类型化模型类）。
3. **请求字段命名**：请求 Hash 字段沿用 API 的 camelCase；`options` / 查询类顶层字段兼容 snake_case 别名。嵌套业务对象请按接口字段名（camelCase）传入。
4. **`submit_task` 返回值**：Ruby 无 `void` 类型；若响应无 `data` 字段，返回完整响应体 Hash（与 Node 运行时行为一致）。
5. **错误 `details`**：使用字符串键 `'traceId'` / `'apiCode'` 对齐 Node 的 JSON 形态；同时提供 `error.trace_id` / `error.api_code` 等 snake_case 读取方法。`SDKError#constant` 为 `api_constant` 的别名。
6. **回调处理**：`on_callback` 接收同步 block `{ |payload, event| ... }`，其返回值作为 `on_callback` 的返回值（Ruby 本身同步执行）。
7. **JSON 数字序列化**：为使签名与 JavaScript `JSON.stringify` 完全一致，签名/请求序列化会将整数值的浮点数格式化为整数（`100.0 -> 100`），并按 JS 规则处理指数与 `-0.0`；这保证同一业务参数在 Node 网关重新序列化后签名仍然一致。
8. **SDK 标识**：`SDK_NAME = 'cregis-cdk/openplatform-ruby'`、`SDK_VERSION = '0.1.0'`、`SDK_LANGUAGE = 'ruby'`，因此 `User-Agent` 为 `cregis-cdk/openplatform-ruby/0.1.0 (ruby)`。
9. **Ruby 版本**：要求 Ruby >= 2.6，仅依赖标准库，无运行时 gem。
10. **常量命名**：`SDKErrorCode` / `CustodyErrorCode` 为 Ruby 模块常量（如 `SDKErrorCode::VALIDATION_MISSING_REQUIRED`），`CUSTODY_ERROR_INFO` 为错误码注册表（Ruby 常量大写约定）。

## License

MIT License，详见 [LICENSE](LICENSE)。
