# frozen_string_literal: true

require_relative 'test_helper'

class SDKErrorTest < Minitest::Test
  include TestSupport

  SDKError = CregisKit::OpenPlatform::SDKError
  SDKErrorCode = CregisKit::OpenPlatform::SDKErrorCode
  CustodyErrorCode = CregisKit::OpenPlatform::CustodyErrorCode
  ERROR_CODE_MESSAGES = CregisKit::OpenPlatform::ERROR_CODE_MESSAGES

  def test_exposes_code_http_status_details_and_retryable
    err = SDKError.new(SDKErrorCode::API_ERROR, 'boom', 500, traceId: 't1')
    assert_kind_of StandardError, err
    assert_equal 'SDKError', err.name
    assert_equal 'boom', err.message
    assert_equal SDKErrorCode::API_ERROR, err.code
    assert_equal SDKErrorCode::API_ERROR, err.error_code
    assert_equal 500, err.http_status
    assert_equal({ traceId: 't1' }, err.details)
    assert_equal 't1', err.trace_id
    assert_nil err.api_code
    assert err.is_retryable
    assert err.retryable?
  end

  def test_is_not_retryable_for_4xx
    err = SDKError.new(SDKErrorCode::API_ERROR, 'bad', 400)
    refute err.is_retryable
    refute err.retryable?
  end

  def test_is_retryable_for_timeout_code
    err = SDKError.new(SDKErrorCode::HTTP_TIMEOUT, 'timeout')
    assert err.is_retryable
  end

  def test_config_error
    err = SDKError.config_error(SDKErrorCode::CONFIG_MISSING_APP_ID, 'appId is required')
    assert_equal SDKErrorCode::CONFIG_MISSING_APP_ID, err.code
    assert_equal 'appId is required', err.message
    assert_nil err.http_status
    refute err.retryable?
  end

  def test_network_error_for_timeout
    err = SDKError.network_error(Timeout::Error.new('execution expired'))
    assert_equal SDKErrorCode::HTTP_TIMEOUT, err.code
    assert_equal 'Request timeout', err.message
    assert_equal 0, err.http_status
    assert err.retryable?
  end

  def test_network_error_for_connection_failure
    err = SDKError.network_error(StandardError.new('Connection refused'))
    assert_equal SDKErrorCode::HTTP_NETWORK_ERROR, err.code
    assert_equal 'Network error: Connection refused', err.message
    assert_equal 0, err.http_status
    assert err.retryable?
  end

  def test_to_h
    err = SDKError.new(SDKErrorCode::API_ERROR, 'boom')
    hash = err.to_h
    assert_equal 'SDKError', hash[:name]
    assert_equal SDKErrorCode::API_ERROR, hash[:code]
    assert_equal 'boom', hash[:message]
    refute hash[:is_retryable]

    json = JSON.parse(err.to_json)
    assert_equal 'SDKError', json['name']
    assert_equal SDKErrorCode::API_ERROR, json['code']
  end

  def test_from_api_response_maps_gateway_codes
    {
      40_001 => SDKErrorCode::VALIDATION_MISSING_REQUIRED,
      40_002 => SDKErrorCode::VALIDATION_INVALID_FORMAT,
      40_101 => SDKErrorCode::API_UNAUTHORIZED,
      40_102 => SDKErrorCode::API_UNAUTHORIZED,
      40_103 => SDKErrorCode::API_UNAUTHORIZED,
      40_104 => SDKErrorCode::API_UNAUTHORIZED,
      40_105 => SDKErrorCode::API_UNAUTHORIZED,
      40_106 => SDKErrorCode::API_UNAUTHORIZED,
      40_107 => SDKErrorCode::API_UNAUTHORIZED,
      40_301 => SDKErrorCode::API_FORBIDDEN,
      40_401 => SDKErrorCode::API_NOT_FOUND,
      40_901 => SDKErrorCode::API_CONFLICT,
      40_902 => SDKErrorCode::API_CONFLICT,
      42_901 => SDKErrorCode::API_RATE_LIMITED,
      50_001 => SDKErrorCode::API_SERVER_ERROR,
      50_301 => SDKErrorCode::API_SERVER_ERROR
    }.each do |api_code, expected|
      err = SDKError.from_api_response(api_code, 'x', 400, 't')
      assert_equal expected, err.code, "apiCode #{api_code} should map to #{expected}"
      assert_equal api_code, err.api_code
      assert_equal 't', err.trace_id
    end
  end

  def test_from_api_response_details
    err = SDKError.from_api_response(40_301, 'x', 403, 'trace-1')
    assert_equal({ 'traceId' => 'trace-1', 'apiCode' => 40_301 }, err.details)
    assert_equal 403, err.http_status
  end

  def test_from_api_response_maps_upstream_500
    err = SDKError.from_api_response(500, 'dropped', 502)
    assert_equal SDKErrorCode::API_SERVER_ERROR, err.code
    assert_includes err.message, 'Upstream failure (gateway dropped custody body): dropped'
    assert err.retryable?
  end

  def test_from_api_response_maps_unknown_4xxxx
    err = SDKError.from_api_response(45_000, 'custom', 400, 't')
    assert_equal SDKErrorCode::API_ERROR, err.code
    assert_includes err.message, '[45000]'
  end

  def test_from_api_response_maps_unknown_code
    err = SDKError.from_api_response(99_999, 'custom', 400)
    assert_equal SDKErrorCode::API_ERROR, err.code
    assert_equal 'custom', err.message
  end

  def test_maps_custody_board_not_exist
    err = SDKError.from_api_response(400_030, 'BOARD_NOT_EXIST', 200, 't')
    assert_equal SDKErrorCode::CUSTODY_STATE_ERROR, err.code
    assert_equal 400_030, err.api_code
    assert_equal 'BOARD_NOT_EXIST', err.api_constant
    assert_equal 'BOARD_NOT_EXIST', err.constant
    assert_equal 'STATE', err.category
    assert_includes err.message, 'BOARD_NOT_EXIST'
    assert_includes err.message, 'AVAILABLE board'
    refute err.is_retryable
    assert err.custody_error?
  end

  def test_custody_error_keeps_custom_message
    err = SDKError.from_api_response(400_030, 'custom detail', 200)
    assert_equal 'Custody error [400030] BOARD_NOT_EXIST: custom detail', err.message
  end

  def test_maps_custody_account_not_exist_and_registry_lookup
    err = SDKError.from_api_response(400_006, 'ACCOUNT_NOT_EXIST', 200)
    assert_equal SDKErrorCode::CUSTODY_STATE_ERROR, err.code
    assert_includes err.message, 'does not belong to this company'
    info = CregisKit::OpenPlatform.custody_error_info(400_006)
    assert_includes info.meaning_zh, '账户不存在'
    assert_equal 'ACCOUNT_NOT_EXIST', info.constant
  end

  def test_maps_custody_resource_key_missing
    err = SDKError.from_api_response(400_103, 'THIRD_PARTY_RESOURCE_KEY_NOT_EXISTS', 200)
    assert_equal SDKErrorCode::CUSTODY_RESOURCE_NOT_EXISTS, err.code
    assert_equal 'AUTH', err.category
    refute err.retryable?
  end

  def test_maps_custody_insufficient_funds
    [300_004, 400_440].each do |code|
      err = SDKError.from_api_response(code, 'X', 200)
      assert_equal SDKErrorCode::CUSTODY_INSUFFICIENT_FUNDS, err.code, "code #{code}"
    end
  end

  def test_maps_custody_validation_code
    err = SDKError.from_api_response(400_216, 'NETWORK_NOT_SUPPORT', 200)
    assert_equal SDKErrorCode::CUSTODY_VALIDATION_ERROR, err.code
  end

  def test_maps_custody_validation_with_custom_message
    err = SDKError.from_api_response(400_099, 'weak password', 200)
    assert_equal SDKErrorCode::CUSTODY_VALIDATION_ERROR, err.code
    assert_includes err.message, 'weak password'
    assert_equal 'PASSWORD_FORMAT_ERROR', err.api_constant
  end

  def test_maps_custody_infra_to_business_error_but_retryable
    err = SDKError.from_api_response(400_012, 'gateway said no', 200)
    assert_equal SDKErrorCode::CUSTODY_BUSINESS_ERROR, err.code
    assert_equal 'INFRA', err.category
    assert err.retryable?
  end

  def test_flags_infra_codes_as_retryable
    err = SDKError.from_api_response(400_441, 'ADDRESS_BALANCE_CHECK_FAILED', 200)
    assert_equal 'INFRA', err.category
    assert err.is_retryable
  end

  def test_gateway_500_is_retryable_with_http_status
    err = SDKError.from_api_response(500, 'Request failed with status code 502', 500)
    assert_equal SDKErrorCode::API_SERVER_ERROR, err.code
    assert_nil err.api_constant
    assert err.is_retryable
  end

  def test_helpers
    custody = SDKError.from_api_response(400_030, 'x', 200)
    auth = SDKError.from_api_response(40_102, 'x', 401)
    retryable = SDKError.from_api_response(400_441, 'x', 200)

    assert CregisKit::OpenPlatform.custody_error?(custody)
    refute CregisKit::OpenPlatform.custody_error?(auth)
    refute CregisKit::OpenPlatform.custody_error?(StandardError.new('x'))
    assert CregisKit::OpenPlatform.retryable_error?(retryable)
    refute CregisKit::OpenPlatform.retryable_error?(custody)
    assert CregisKit::OpenPlatform.custody_error_info(400_030)
    assert_nil CregisKit::OpenPlatform.custody_error_info(99_999)
  end

  def test_registry_is_consistent
    CustodyErrorCode.constants.each do |name|
      code = CustodyErrorCode.const_get(name)
      info = CregisKit::OpenPlatform::CUSTODY_ERROR_INFO[code]
      refute_nil info, "missing registry entry for #{name}"
      assert_equal name.to_s, info.constant
      assert_equal code, info.code
      refute_nil info.meaning
      refute_nil info.meaning_zh
      refute_nil info.category
    end
  end

  def test_error_code_messages_covers_all_sdk_error_codes
    SDKErrorCode.constants.each do |name|
      code = SDKErrorCode.const_get(name)
      assert ERROR_CODE_MESSAGES[code], "missing message for #{code}"
    end
  end
end
