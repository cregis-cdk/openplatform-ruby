# frozen_string_literal: true

module CregisCdk
  module OpenPlatform
    # Business error codes thrown by the custody backend behind the gateway.
    module CustodyErrorCode
      ONLY_ACQUIRING_ACCOUNT_ALLOWED = 120_042
      ACCOUNT_BALANCE_NOT_ENOUGH = 300_004
      TASK_NOT_FOUND = 400_001
      INIT_BOARD_FAILED = 400_005
      ACCOUNT_NOT_EXIST = 400_006
      BOARD_EXIST = 400_008
      OPERATION_NOT_SUPPORT = 400_011
      CREATE_ADDRESS_FAILED = 400_012
      UPDATE_ACCOUNT_FAILED = 400_013
      MERCHANT_ACCOUNT_NOT_EXIST = 400_026
      WHITELIST_UPDATE_IN_PROGRESS = 400_027
      BOARD_NOT_EXIST = 400_030
      CREATE_VAULT_FAILED = 400_036
      ACCOUNT_UNIT_NOT_EXIST = 400_042
      ACCOUNT_GROUP_NOT_ACTIVATED = 400_048
      CONTRACT_FACTORY_DEPLOY_FAILED = 400_056
      ACCOUNT_UNIT_NAME_EXIST = 400_062
      PUBLIC_KEY_EXIST = 400_067
      SIGNER_NOT_EXIST_OR_NOT_ENOUGH = 400_070
      ACCOUNT_POOLING = 400_083
      PASSWORD_FORMAT_ERROR = 400_099
      INVALID_PAYOUT_AMOUNT = 400_101
      ENERGY_PERIOD_NOT_START = 400_102
      THIRD_PARTY_RESOURCE_KEY_NOT_EXISTS = 400_103
      MERCHANT_NOT_EXIST = 400_109
      INIT_TREASURY_UNIT_FAILED = 400_112
      BOARD_UPDATE_IN_PROGRESS = 400_119
      FUNDFLOW_UPDATE_IN_PROGRESS = 400_120
      MERCHANT_PROJECT_NOT_EXIST = 400_127
      PAY_TO_ADDRESS_EXCEED_LIMIT = 400_214
      COIN_ACCOUNT_ALREADY_EXISTS = 400_215
      NETWORK_NOT_SUPPORT = 400_216
      CREATE_MERCHANT_FAILED = 400_438
      ADDRESS_BALANCE_NOT_ENOUGH = 400_440
      ADDRESS_BALANCE_CHECK_FAILED = 400_441
    end

    # Metadata for a custody business error code.
    CustodyErrorInfo = Struct.new(
      :code, :constant, :meaning, :meaning_zh, :category, :retryable,
      keyword_init: true
    )

    # Registry of custody business codes -> CustodyErrorInfo.
    CUSTODY_ERROR_INFO = {
      120042 => CustodyErrorInfo.new(
        code: 120042,
        constant: 'ONLY_ACQUIRING_ACCOUNT_ALLOWED',
        meaning: "Only platform-created acquiring accounts can be used as the pooling source",
        meaning_zh: "归集来源账户不是 platform 创建的 acquiring 账户",
        category: 'VALIDATION',
        retryable: false
      ),
      300004 => CustodyErrorInfo.new(
        code: 300004,
        constant: 'ACCOUNT_BALANCE_NOT_ENOUGH',
        meaning: "Payout account balance is insufficient (or the freeze-row update matched 0 rows; pooling found no usable address / estimated amount below the requested amount)",
        meaning_zh: "出金账户余额不足；账户冻结行更新影响行数为 0；归集时无可用地址或预估金额不足",
        category: 'CAPACITY',
        retryable: false
      ),
      400001 => CustodyErrorInfo.new(
        code: 400001,
        constant: 'TASK_NOT_FOUND',
        meaning: "taskId is empty, the task does not exist, or the task does not belong to this resource key",
        meaning_zh: "`taskId` 为空、按 taskId / 主键都查不到、或任务 ecode 与当前 key 不一致",
        category: 'STATE',
        retryable: false
      ),
      400005 => CustodyErrorInfo.new(
        code: 400005,
        constant: 'INIT_BOARD_FAILED',
        meaning: "Board threshold is invalid (<= 0 or greater than the guardian count), or the TrustVault initBoard call failed",
        meaning_zh: "初始化 Board 时门限非法（≤0 或 > 守护人数），或 TrustVault `initBoard` 非 200",
        category: 'STATE',
        retryable: false
      ),
      400006 => CustodyErrorInfo.new(
        code: 400006,
        constant: 'ACCOUNT_NOT_EXIST',
        meaning: "Account does not exist or does not belong to this company",
        meaning_zh: "账户不存在或不属于当前企业：加币种引用外部账户、创建地址、出金、归集、修改资金流、修改白名单",
        category: 'STATE',
        retryable: false
      ),
      400008 => CustodyErrorInfo.new(
        code: 400008,
        constant: 'BOARD_EXIST',
        meaning: "The company already has an AVAILABLE or PENDING board; duplicate initialization is not allowed",
        meaning_zh: "企业已有 `AVAILABLE` 或 `PENDING` 的 Board，不允许重复初始化",
        category: 'STATE',
        retryable: false
      ),
      400011 => CustodyErrorInfo.new(
        code: 400011,
        constant: 'OPERATION_NOT_SUPPORT',
        meaning: "Unsupported operation (accountType not PAYIN/PAYOUT/PRIMARY, payout operation not payout/withdraw/allocate, or ecode mismatch when adding a user)",
        meaning_zh: "添加用户时 ecode 与 key 所属企业不一致；地址查询的 accountType 非 PAYIN/PAYOUT/PRIMARY；出金 operation 非 payout/withdraw/allocate",
        category: 'VALIDATION',
        retryable: false
      ),
      400012 => CustodyErrorInfo.new(
        code: 400012,
        constant: 'CREATE_ADDRESS_FAILED',
        meaning: "TrustVault getAddress failed while adding a network or creating an address",
        meaning_zh: "加币种新增网络、或按账户创建地址时，TrustVault `getAddress` 非 200",
        category: 'INFRA',
        retryable: true
      ),
      400013 => CustodyErrorInfo.new(
        code: 400013,
        constant: 'UPDATE_ACCOUNT_FAILED',
        meaning: "Unexpected error while creating a payout or submitting a task (catch-all)",
        meaning_zh: "出金、提交任务的兜底 catch：任何非 `SparkException` 的异常",
        category: 'INFRA',
        retryable: true
      ),
      400026 => CustodyErrorInfo.new(
        code: 400026,
        constant: 'MERCHANT_ACCOUNT_NOT_EXIST',
        meaning: "Account does not belong to the current ecode / unit when updating the whitelist",
        meaning_zh: "CRM 错误码：白名单变更时账户不属于当前 ecode / unit",
        category: 'STATE',
        retryable: false
      ),
      400027 => CustodyErrorInfo.new(
        code: 400027,
        constant: 'WHITELIST_UPDATE_IN_PROGRESS',
        meaning: "A whitelist change for this account is already PENDING",
        meaning_zh: "同账户已有 `PENDING` 的白名单变更",
        category: 'STATE',
        retryable: false
      ),
      400030 => CustodyErrorInfo.new(
        code: 400030,
        constant: 'BOARD_NOT_EXIST',
        meaning: "The company has no AVAILABLE board (required for board update, fund control and whitelist changes)",
        meaning_zh: "修改 Board、资金流、白名单时企业没有 `AVAILABLE` 的 Board",
        category: 'STATE',
        retryable: false
      ),
      400036 => CustodyErrorInfo.new(
        code: 400036,
        constant: 'CREATE_VAULT_FAILED',
        meaning: "Project creation returned null or vault initialization failed during merchant registration",
        meaning_zh: "三方注册企业时建项目返回 null，或 `ProjectInitHandler` 创建金库失败",
        category: 'INFRA',
        retryable: true
      ),
      400042 => CustodyErrorInfo.new(
        code: 400042,
        constant: 'ACCOUNT_UNIT_NOT_EXIST',
        meaning: "Treasury unit does not exist, does not belong to this company, or was not created by this developer",
        meaning_zh: "unit 不存在、不属于当前企业，或不是当前开发者创建的",
        category: 'STATE',
        retryable: false
      ),
      400048 => CustodyErrorInfo.new(
        code: 400048,
        constant: 'ACCOUNT_GROUP_NOT_ACTIVATED',
        meaning: "Payout account is not activated (status = 0)",
        meaning_zh: "出金账户 `status = 0`（未激活）",
        category: 'STATE',
        retryable: false
      ),
      400056 => CustodyErrorInfo.new(
        code: 400056,
        constant: 'CONTRACT_FACTORY_DEPLOY_FAILED',
        meaning: "Contract factory deployment failed for the new network",
        meaning_zh: "创建 unit、加币种时新网络的合约工厂部署失败",
        category: 'INFRA',
        retryable: true
      ),
      400062 => CustodyErrorInfo.new(
        code: 400062,
        constant: 'ACCOUNT_UNIT_NAME_EXIST',
        meaning: "A custom treasury unit with this name already exists in the company",
        meaning_zh: "自定义 unit 名称在企业内已存在",
        category: 'STATE',
        retryable: false
      ),
      400067 => CustodyErrorInfo.new(
        code: 400067,
        constant: 'PUBLIC_KEY_EXIST',
        meaning: "Public key is already used by another user, or the same email tried to change its public key",
        meaning_zh: "公钥已被其他用户占用；或同一邮箱试图更换公钥",
        category: 'STATE',
        retryable: false
      ),
      400070 => CustodyErrorInfo.new(
        code: 400070,
        constant: 'SIGNER_NOT_EXIST_OR_NOT_ENOUGH',
        meaning: "No signers available (guardians list empty, or the users have no public key bound)",
        meaning_zh: "初始化 Board 时 guardians 为空；加币种下发资金流任务时 TrustVault 未返回签名人",
        category: 'STATE',
        retryable: false
      ),
      400083 => CustodyErrorInfo.new(
        code: 400083,
        constant: 'ACCOUNT_POOLING',
        meaning: "This account is already being pooled (Redis pooling lock is held)",
        meaning_zh: "该账户正在归集中（Redis 归集锁被占用）",
        category: 'STATE',
        retryable: false
      ),
      400099 => CustodyErrorInfo.new(
        code: 400099,
        constant: 'PASSWORD_FORMAT_ERROR',
        meaning: "Password is empty, shorter than 8 characters, or lacks 3 of upper / lower / digit / special",
        meaning_zh: "密码为空、长度不足 8 位，或大小写/数字/特殊字符不足 3 类",
        category: 'VALIDATION',
        retryable: false
      ),
      400101 => CustodyErrorInfo.new(
        code: 400101,
        constant: 'INVALID_PAYOUT_AMOUNT',
        meaning: "Aggregated payout amount is <= 0",
        meaning_zh: "出金 payTo 按地址聚合后总金额 ≤ 0",
        category: 'VALIDATION',
        retryable: false
      ),
      400102 => CustodyErrorInfo.new(
        code: 400102,
        constant: 'ENERGY_PERIOD_NOT_START',
        meaning: "TRON energy rental failed during pooling",
        meaning_zh: "归集时 TRON 能量租赁失败",
        category: 'INFRA',
        retryable: true
      ),
      400103 => CustodyErrorInfo.new(
        code: 400103,
        constant: 'THIRD_PARTY_RESOURCE_KEY_NOT_EXISTS',
        meaning: "resourceAccessKey is empty, does not exist, or is not ACTIVE",
        meaning_zh: "`resourceAccessKey` 为空、不存在或状态非 `ACTIVE`（除注册企业外所有接口）",
        category: 'AUTH',
        retryable: false
      ),
      400109 => CustodyErrorInfo.new(
        code: 400109,
        constant: 'MERCHANT_NOT_EXIST',
        meaning: "Merchant ecode is empty or the merchant does not exist",
        meaning_zh: "企业 ecode 为空或企业不存在（注册企业的入驻编排链路）",
        category: 'STATE',
        retryable: false
      ),
      400112 => CustodyErrorInfo.new(
        code: 400112,
        constant: 'INIT_TREASURY_UNIT_FAILED',
        meaning: "TrustVault treasury unit initialization failed or returned a different account count",
        meaning_zh: "TrustVault 初始化 unit 非 200，或返回账户数与请求不一致",
        category: 'INFRA',
        retryable: true
      ),
      400119 => CustodyErrorInfo.new(
        code: 400119,
        constant: 'BOARD_UPDATE_IN_PROGRESS',
        meaning: "A board change is already PENDING",
        meaning_zh: "已有 `PENDING` 的 Board 变更",
        category: 'STATE',
        retryable: false
      ),
      400120 => CustodyErrorInfo.new(
        code: 400120,
        constant: 'FUNDFLOW_UPDATE_IN_PROGRESS',
        meaning: "A fund-flow change for this vault account is already PENDING",
        meaning_zh: "同金库账户已有 `PENDING` 的资金流变更",
        category: 'STATE',
        retryable: false
      ),
      400127 => CustodyErrorInfo.new(
        code: 400127,
        constant: 'MERCHANT_PROJECT_NOT_EXIST',
        meaning: "No project found for the merchant / treasury unit",
        meaning_zh: "按 key 的企业找不到项目；出金时按 unit 找不到项目",
        category: 'STATE',
        retryable: false
      ),
      400214 => CustodyErrorInfo.new(
        code: 400214,
        constant: 'PAY_TO_ADDRESS_EXCEED_LIMIT',
        meaning: "Too many payTo addresses (network limit, default 150); one-to-many payouts are not allowed when Travel Rule is enabled",
        meaning_zh: "出金付款地址数超过网络上限（默认 150）；Travel Rule 开启时一对多付款",
        category: 'VALIDATION',
        retryable: false
      ),
      400215 => CustodyErrorInfo.new(
        code: 400215,
        constant: 'COIN_ACCOUNT_ALREADY_EXISTS',
        meaning: "This coin + network already exists on the unit",
        meaning_zh: "加币种时该币种 + 网络已存在",
        category: 'STATE',
        retryable: false
      ),
      400216 => CustodyErrorInfo.new(
        code: 400216,
        constant: 'NETWORK_NOT_SUPPORT',
        meaning: "The new network is not supported by the project",
        meaning_zh: "加币种的新网络不在项目支持网络内",
        category: 'VALIDATION',
        retryable: false
      ),
      400438 => CustodyErrorInfo.new(
        code: 400438,
        constant: 'CREATE_MERCHANT_FAILED',
        meaning: "Merchant persistence returned null during merchant registration",
        meaning_zh: "三方注册企业时企业落库返回 null",
        category: 'INFRA',
        retryable: true
      ),
      400440 => CustodyErrorInfo.new(
        code: 400440,
        constant: 'ADDRESS_BALANCE_NOT_ENOUGH',
        meaning: "Source address is empty, or its available amount (excluding held funds and in-flight payouts) cannot cover this payout",
        meaning_zh: "出金来源地址为空；或地址可用额（扣除隔离资金与其他在途出金）不足以覆盖本单",
        category: 'CAPACITY',
        retryable: false
      ),
      400441 => CustodyErrorInfo.new(
        code: 400441,
        constant: 'ADDRESS_BALANCE_CHECK_FAILED',
        meaning: "Could not acquire the payout address lock (held by another request, or Redis is unavailable)",
        meaning_zh: "出金地址锁获取失败、被其他请求持有，或 Redis 不可用（fail-closed）",
        category: 'INFRA',
        retryable: true
      )
    }.freeze
  end
end
