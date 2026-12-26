# frozen_string_literal: true

require_relative 'test_helper'

class ClientConfigTest < Minitest::Test
  include TestSupport

  CregisCdkClient = CregisCdk::OpenPlatform::CregisCdkClient
  SDKError = CregisCdk::OpenPlatform::SDKError
  SDKErrorCode = CregisCdk::OpenPlatform::SDKErrorCode

  def test_validates_base_url
    error = assert_raises(SDKError) { make_client(TestSupport::FakeTransport.new, base_url: nil) }
    assert_equal SDKErrorCode::CONFIG_MISSING_BASE_URL, error.code
    assert_equal 'baseUrl is required', error.message
  end

  def test_validates_app_id_presence
    error = assert_raises(SDKError) { make_client(TestSupport::FakeTransport.new, app_id: nil) }
    assert_equal SDKErrorCode::CONFIG_MISSING_APP_ID, error.code
    assert_equal 'appId is required', error.message
  end

  def test_validates_app_id_uuid_format
    error = assert_raises(SDKError) { make_client(TestSupport::FakeTransport.new, app_id: 'not-a-uuid') }
    assert_equal SDKErrorCode::CONFIG_INVALID_APP_ID, error.code
    assert_equal 'appId must be a valid UUID', error.message
  end

  def test_validates_app_secret
    error = assert_raises(SDKError) { make_client(TestSupport::FakeTransport.new, app_secret: nil) }
    assert_equal SDKErrorCode::CONFIG_MISSING_APP_SECRET, error.code
    assert_equal 'appSecret is required', error.message
  end

  def test_rejects_empty_string_config_values
    error = assert_raises(SDKError) { make_client(TestSupport::FakeTransport.new, base_url: '') }
    assert_equal SDKErrorCode::CONFIG_MISSING_BASE_URL, error.code
  end

  def test_defaults
    transport = TestSupport::FakeTransport.new
    client = make_client(transport)
    assert_equal 30, client.timeout
    assert_equal false, client.debug
    assert_equal 300_000, client.callback_timestamp_tolerance_ms
    assert_equal BASE_URL, client.base_url
    assert_equal APP_ID, client.app_id
    assert_same transport, client.transport
    assert_same transport, client.http_client.transport
  end

  def test_custom_timeout_debug_and_tolerance
    client = make_client(
      TestSupport::FakeTransport.new,
      timeout: 5,
      debug: true,
      callback_timestamp_tolerance_ms: 1000
    )
    assert_equal 5, client.timeout
    assert_equal true, client.debug
    assert_equal 1000, client.callback_timestamp_tolerance_ms
  end

  def test_accepts_positional_hash_with_camel_case_string_keys
    transport = TestSupport::FakeTransport.new
    client = CregisCdkClient.new({
      'baseUrl' => BASE_URL,
      'appId' => APP_ID,
      'appSecret' => APP_SECRET,
      'timeout' => 7,
      'callbackTimestampToleranceMs' => 1234,
      'transport' => transport
    })
    assert_equal 7, client.timeout
    assert_equal 1234, client.callback_timestamp_tolerance_ms
  end

  def test_accepts_keyword_arguments
    client = CregisCdkClient.new(
      base_url: BASE_URL,
      app_id: APP_ID,
      app_secret: APP_SECRET,
      timeout: 9
    )
    assert_equal 9, client.timeout
    assert_kind_of CregisCdk::OpenPlatform::Transports::NetHttp, client.transport
  end

  def test_config_excludes_secret
    client = make_client(TestSupport::FakeTransport.new)
    assert_equal(
      { base_url: BASE_URL, app_id: APP_ID, timeout: 30, debug: false },
      client.config
    )
    refute client.config.key?(:app_secret)
  end
end

class ClientTest < Minitest::Test
  include TestSupport

  Signature = CregisCdk::OpenPlatform::Signature

  SIMPLE_RESOURCE_METHODS = [
    ['create_treasury_unit', '/api/thirdparty/treasury/create'],
    ['create_custom_unit', '/api/thirdparty/treasury/create-custom'],
    ['get_treasury_unit_address', '/api/thirdparty/treasury/address'],
    ['pooling', '/api/thirdparty/treasury/pooling'],
    ['add_user', '/api/thirdparty/user/add'],
    ['init_board', '/api/thirdparty/board/init'],
    ['update_board', '/api/thirdparty/board/update'],
    ['add_coins', '/api/thirdparty/treasury/add-coins'],
    ['update_fund_control', '/api/thirdparty/treasury/fund-control-update'],
    ['update_whitelist', '/api/thirdparty/treasury/whitelist-update'],
    ['create_payout', '/api/thirdparty/treasury/payout']
  ].freeze

  def test_simple_resource_signed_methods
    SIMPLE_RESOURCE_METHODS.each do |method_name, path|
      transport = TestSupport::FakeTransport.new
      client = make_client(transport)
      request = { 'unitId' => 7, 'remark' => 'r' }

      result = client.public_send(method_name, AUTHORIZATION_ID, request)

      assert_equal({}, result, method_name)
      assert_signed_request(transport.last_request, path, request, method_name: method_name)
    end
  end

  def test_get_authorization_url_uses_basic_signature
    transport = TestSupport::FakeTransport.new
    client = make_client(transport)
    params = {
      permissions: %w[read write],
      state: 'state-1',
      callback: 'https://cb.example',
      token: 'tok-1',
      redirectUri: 'https://ignored.example'
    }
    expected_business = {
      'permissions' => %w[read write],
      'state' => 'state-1',
      'callback' => 'https://cb.example',
      'token' => 'tok-1'
    }
    result = client.get_authorization_url(params)

    assert_equal({}, result)
    payload = assert_signed_request(
      transport.last_request,
      '/api/thirdparty/oauth/authorizeUrl',
      expected_business,
      resource: false,
      method_name: 'get_authorization_url'
    )
    assert_equal %w[permissions state callback token], payload['business'].keys
  end

  def test_get_authorization_url_omits_optional_fields_when_absent
    transport = TestSupport::FakeTransport.new
    client = make_client(transport)
    client.get_authorization_url(permissions: ['read'], state: 's')

    payload = parse_body(transport.last_request)
    assert_equal({ 'permissions' => ['read'], 'state' => 's' }, payload['business'])
    assert_signed_request(
      transport.last_request,
      '/api/thirdparty/oauth/authorizeUrl',
      { 'permissions' => ['read'], 'state' => 's' },
      resource: false,
      method_name: 'get_authorization_url'
    )
  end

  def test_list_treasury_units_maps_options
    transport = TestSupport::FakeTransport.new(
      [json_response('code' => 200, 'message' => 'ok', 'data' => [{ 'id' => 1 }])]
    )
    client = make_client(transport)
    result = client.list_treasury_units(
      AUTHORIZATION_ID,
      page_size: 20,
      page_num: 2,
      sort_fields: 'id desc'
    )

    assert_equal [{ 'id' => 1 }], result
    assert_signed_request(
      transport.last_request,
      '/api/thirdparty/treasury/list',
      { 'pageSize' => 20, 'pageNum' => 2, 'sortFields' => 'id desc' },
      method_name: 'list_treasury_units'
    )
  end

  def test_list_treasury_units_omits_falsy_options
    transport = TestSupport::FakeTransport.new
    client = make_client(transport)
    client.list_treasury_units(AUTHORIZATION_ID, { page_size: 0, page_num: 1 })

    payload = parse_body(transport.last_request)
    assert_equal({ 'pageNum' => 1 }, payload['business'])
  end

  def test_get_unit_address_by_account_uses_account_id_in_path
    transport = TestSupport::FakeTransport.new
    client = make_client(transport)
    request = { 'coinId' => 'CLCC', 'network' => 'ethereum', 'pageSize' => 10 }
    client.get_unit_address_by_account(AUTHORIZATION_ID, 88, request)

    assert_signed_request(
      transport.last_request,
      '/api/thirdparty/treasury/address-by-account/88',
      request,
      method_name: 'get_unit_address_by_account'
    )
  end

  def test_get_unit_address_by_account_defaults_to_empty_request
    transport = TestSupport::FakeTransport.new
    client = make_client(transport)
    client.get_unit_address_by_account(AUTHORIZATION_ID, 88)

    payload = parse_body(transport.last_request)
    assert_equal({}, payload['business'])
  end

  def test_list_unit_account_uses_unit_id_in_path_with_empty_business
    transport = TestSupport::FakeTransport.new
    client = make_client(transport)
    client.list_unit_account(AUTHORIZATION_ID, 42)

    payload = assert_signed_request(
      transport.last_request,
      '/api/thirdparty/treasury/list-unit-account/42',
      {},
      method_name: 'list_unit_account'
    )
    assert_equal({}, payload['business'])
  end

  def test_create_unit_address_encodes_path_segments
    transport = TestSupport::FakeTransport.new
    client = make_client(transport)
    request = {
      unit_id: 5,
      account_type: 'PAYIN',
      network: 'eth main',
      coin_id: 'CLCC',
      number: 3
    }
    client.create_unit_address(AUTHORIZATION_ID, request)

    payload = assert_signed_request(
      transport.last_request,
      '/api/thirdparty/treasury/create-unit-address/5/PAYIN/eth%20main/CLCC/3',
      {},
      method_name: 'create_unit_address'
    )
    assert_equal({}, payload['business'])
  end

  def test_create_unit_address_accepts_camel_case_request_keys
    transport = TestSupport::FakeTransport.new
    client = make_client(transport)
    request = {
      'unitId' => 5,
      'accountType' => 'PAYIN',
      'network' => 'ethereum',
      'coinId' => 'CLCC',
      'number' => 3
    }
    client.create_unit_address(AUTHORIZATION_ID, request)

    assert_signed_request(
      transport.last_request,
      '/api/thirdparty/treasury/create-unit-address/5/PAYIN/ethereum/CLCC/3',
      {},
      method_name: 'create_unit_address'
    )
  end

  def test_create_unit_address_by_account
    transport = TestSupport::FakeTransport.new
    client = make_client(transport)
    client.create_unit_address_by_account(AUTHORIZATION_ID, 5, 3)

    assert_signed_request(
      transport.last_request,
      '/api/thirdparty/treasury/create-unit-address-by-account/5/3',
      {},
      method_name: 'create_unit_address_by_account'
    )
  end

  def test_register_merchant_without_authorization_uses_basic_signature
    transport = TestSupport::FakeTransport.new
    client = make_client(transport)
    request = { 'legalName' => 'Acme Ltd', 'appId' => APP_ID }
    client.register_merchant(request)

    payload = assert_signed_request(
      transport.last_request,
      '/api/thirdparty/merchant/register',
      request,
      resource: false,
      method_name: 'register_merchant'
    )
    refute payload['basic'].key?('authorizationId')
  end

  def test_register_merchant_with_authorization_uses_resource_signature
    transport = TestSupport::FakeTransport.new
    client = make_client(transport)
    request = { 'legalName' => 'Acme Ltd', 'appId' => APP_ID }
    client.register_merchant(request, AUTHORIZATION_ID)

    payload = assert_signed_request(
      transport.last_request,
      '/api/thirdparty/merchant/register',
      request,
      resource: true,
      method_name: 'register_merchant'
    )
    assert_equal AUTHORIZATION_ID, payload['basic']['authorizationId']
  end

  def test_register_merchant_treats_blank_authorization_id_as_absent
    transport = TestSupport::FakeTransport.new
    client = make_client(transport)
    client.register_merchant({ 'legalName' => 'Acme Ltd' }, '')

    payload = parse_body(transport.last_request)
    refute payload['basic'].key?('authorizationId')
    assert_signed_request(
      transport.last_request,
      '/api/thirdparty/merchant/register',
      { 'legalName' => 'Acme Ltd' },
      resource: false,
      method_name: 'register_merchant'
    )
  end

  def test_submit_task
    transport = TestSupport::FakeTransport.new
    client = make_client(transport)
    request = { 'confirmed' => true, 'signatures' => { 'signer-1' => ['sig-1'] } }
    client.submit_task(AUTHORIZATION_ID, 'task-123', request)

    assert_signed_request(
      transport.last_request,
      '/api/thirdparty/treasury/submit-task/task-123',
      request,
      method_name: 'submit_task'
    )
  end

  def test_list_tasks_with_snake_case_options
    transport = TestSupport::FakeTransport.new
    client = make_client(transport)
    client.list_tasks(
      AUTHORIZATION_ID,
      page_num: 1,
      page_size: 50,
      business_id: 'B1',
      task_type: 'orders',
      task_id: 'T1',
      state: 'AUDITING',
      unexpected: 'ignored'
    )

    assert_signed_request(
      transport.last_request,
      '/api/thirdparty/treasury/tasks',
      {
        'pageNum' => 1,
        'pageSize' => 50,
        'businessId' => 'B1',
        'taskType' => 'orders',
        'taskId' => 'T1',
        'state' => 'AUDITING'
      },
      method_name: 'list_tasks'
    )
  end

  def test_list_tasks_with_camel_case_options
    transport = TestSupport::FakeTransport.new
    client = make_client(transport)
    client.list_tasks(AUTHORIZATION_ID, 'pageNum' => 2, 'businessId' => 'B2')

    payload = parse_body(transport.last_request)
    assert_equal({ 'pageNum' => 2, 'businessId' => 'B2' }, payload['business'])
  end

  def test_get_task_detail
    transport = TestSupport::FakeTransport.new
    client = make_client(transport)
    client.get_task_detail(AUTHORIZATION_ID, business_id: 'B1', task_type: 'orders')

    payload = assert_signed_request(
      transport.last_request,
      '/api/thirdparty/task/detail',
      { 'businessId' => 'B1', 'taskType' => 'orders' },
      method_name: 'get_task_detail'
    )
    assert_equal({ 'businessId' => 'B1', 'taskType' => 'orders' }, payload['business'])
  end

  def test_paginated_queries_share_the_same_business_shape
    {
      'list_transfer_out_orders' => '/api/thirdparty/treasury/transfer-out-orders',
      'list_transfer_in_orders' => '/api/thirdparty/treasury/transfer-in-orders',
      'list_activities' => '/api/thirdparty/treasury/activities',
      'list_fund_records' => '/api/thirdparty/treasury/fund-records',
      'list_unit_fund_records' => '/api/thirdparty/treasury/unit-fund-records'
    }.each do |method_name, path|
      transport = TestSupport::FakeTransport.new
      client = make_client(transport)
      options = {
        page_index: 2,
        page_size: 10,
        sort_fields: 'createTime desc',
        query_list: [{ key: 'status', value: 'SUCCEED' }]
      }
      expected = {
        'pageIndex' => 2,
        'pageSize' => 10,
        'sortFields' => 'createTime desc',
        'queryList' => [{ 'key' => 'status', 'value' => 'SUCCEED' }]
      }

      client.public_send(method_name, AUTHORIZATION_ID, options)

      assert_signed_request(
        transport.last_request,
        path,
        expected,
        method_name: method_name
      )
    end
  end

  def test_pagination_includes_zero_page_index_but_omits_zero_page_size
    transport = TestSupport::FakeTransport.new
    client = make_client(transport)
    client.list_activities(AUTHORIZATION_ID, page_index: 0, page_size: 0, sort_fields: '')

    payload = parse_body(transport.last_request)
    assert_equal({ 'pageIndex' => 0 }, payload['business'])
  end

  private

  def assert_signed_request(record, expected_path, expected_business, resource: true, method_name: nil)
    name = method_name || expected_path

    assert_equal :post, record[:method], "#{name}: method"
    assert_equal BASE_URL + expected_path, record[:url], "#{name}: url"
    assert_equal 'application/json', record[:headers]['Content-Type'], "#{name}: content type"
    assert_equal 'cregis-cdk/openplatform-ruby', record[:headers]['X-SDK-Name'], "#{name}: sdk name"

    payload = parse_body(record)
    assert_equal %w[basic business], payload.keys, "#{name}: envelope keys"

    basic = payload['basic']
    business = payload['business']
    assert_equal APP_ID, basic['appId'], "#{name}: appId"
    assert_kind_of Integer, basic['timestamp'], "#{name}: timestamp type"
    assert_in_delta Time.now.to_i, basic['timestamp'], 5, "#{name}: timestamp value"
    assert_match(/\A[A-Za-z0-9]{32}\z/, basic['nonce'], "#{name}: nonce")
    assert_match(/\A[0-9a-f]{32}\z/, basic['signature'], "#{name}: signature format")

    expected_signature =
      if resource
        assert_equal AUTHORIZATION_ID, basic['authorizationId'], "#{name}: authorizationId"
        Signature.calculate_resource_signature(
          app_id: APP_ID,
          app_secret: APP_SECRET,
          authorization_id: basic['authorizationId'],
          timestamp: basic['timestamp'],
          nonce: basic['nonce'],
          business: business
        )
      else
        refute basic.key?('authorizationId'), "#{name}: unexpected authorizationId"
        Signature.calculate_basic_signature(
          app_id: APP_ID,
          app_secret: APP_SECRET,
          timestamp: basic['timestamp'],
          nonce: basic['nonce'],
          business: business
        )
      end
    assert_equal expected_signature, basic['signature'], "#{name}: signature"
    assert_equal expected_business, business, "#{name}: business" unless expected_business.nil?

    payload
  end
end
