# frozen_string_literal: true

require_relative 'test_helper'

class CallbackServiceTest < Minitest::Test
  include TestSupport

  CallbackService = CregisKit::OpenPlatform::CallbackService

  TIMESTAMP = '1713600000000'
  EVENT = 'transaction.completed'

  GOLDEN_PAYLOAD = {
    'taskId' => 'T-1',
    'amount' => '100',
    'nested' => [{ 'b' => 2, 'a' => 1, 'nullVal' => nil }],
    'floatVal' => 100.0,
    'tiny' => 1e-7
  }.freeze

  GOLDEN_NO_EVENT = '1418db42445cf53606fb05baacec486621429de735625512317d0f73243672bc'
  GOLDEN_EVENT = 'a659d13486dfc8c85498c6cb071cba7f222ebbd3d2dadfdb96e4706055ed6ec6'
  GOLDEN_DATA = '88e3ca97515d7d0e3cf866ece71a62d94d7336c8e1523308c434c9f442a6473c'
  GOLDEN_EVENT_DATA = 'c283da96ecc2cf5512a1d72d9dac830eadb01ccbb4b6e3df6c6f17c38c4fb134'

  def setup
    @service = CallbackService.new
  end

  def test_build_signature_matches_node_golden_vectors
    assert_equal GOLDEN_NO_EVENT, @service.build_signature(
      app_secret: APP_SECRET, app_id: APP_ID, timestamp: TIMESTAMP
    )
    assert_equal GOLDEN_EVENT, @service.build_signature(
      app_secret: APP_SECRET, app_id: APP_ID, timestamp: TIMESTAMP, event: EVENT
    )
    assert_equal GOLDEN_DATA, @service.build_signature(
      app_secret: APP_SECRET, app_id: APP_ID, timestamp: TIMESTAMP, data: GOLDEN_PAYLOAD
    )
    assert_equal GOLDEN_EVENT_DATA, @service.build_signature(
      app_secret: APP_SECRET, app_id: APP_ID, timestamp: TIMESTAMP, event: EVENT,
      data: GOLDEN_PAYLOAD
    )
  end

  def test_verify_signature_accepts_golden_vectors
    assert @service.verify_signature(
      app_secret: APP_SECRET, app_id: APP_ID, timestamp: TIMESTAMP,
      signature: GOLDEN_NO_EVENT
    )
    assert @service.verify_signature(
      app_secret: APP_SECRET, app_id: APP_ID, timestamp: TIMESTAMP,
      signature: GOLDEN_EVENT, event: EVENT
    )
    assert @service.verify_signature(
      app_secret: APP_SECRET, app_id: APP_ID, timestamp: TIMESTAMP,
      signature: GOLDEN_DATA, data: GOLDEN_PAYLOAD
    )
  end

  def test_verify_signature_rejects_invalid_signature
    refute @service.verify_signature(
      app_secret: APP_SECRET, app_id: APP_ID, timestamp: TIMESTAMP,
      signature: 'invalid-signature-hex'
    )
    refute @service.verify_signature(
      app_secret: APP_SECRET, app_id: APP_ID, timestamp: TIMESTAMP,
      signature: nil
    )
  end

  def test_verify_signature_rejects_tampered_data
    signature = @service.build_signature(
      app_secret: APP_SECRET, app_id: APP_ID, timestamp: TIMESTAMP,
      event: EVENT, data: { 'taskId' => 'T-1', 'amount' => '100' }
    )
    refute @service.verify_signature(
      app_secret: APP_SECRET, app_id: APP_ID, timestamp: TIMESTAMP,
      event: EVENT, signature: signature,
      data: { 'taskId' => 'T-1', 'amount' => '999' }
    )
  end

  def test_verify_signature_rejects_wrong_secret
    signature = @service.build_signature(
      app_secret: 'wrong-secret', app_id: APP_ID, timestamp: TIMESTAMP
    )
    refute @service.verify_signature(
      app_secret: APP_SECRET, app_id: APP_ID, timestamp: TIMESTAMP, signature: signature
    )
  end

  def test_signature_is_independent_of_data_key_order
    a = @service.build_signature(
      app_secret: APP_SECRET, app_id: APP_ID, timestamp: TIMESTAMP,
      data: { 'b' => 2, 'a' => 1 }
    )
    b = @service.build_signature(
      app_secret: APP_SECRET, app_id: APP_ID, timestamp: TIMESTAMP,
      data: { 'a' => 1, 'b' => 2 }
    )
    assert_equal a, b
  end

  def test_event_changes_signature
    without_event = @service.build_signature(
      app_secret: APP_SECRET, app_id: APP_ID, timestamp: TIMESTAMP
    )
    with_event = @service.build_signature(
      app_secret: APP_SECRET, app_id: APP_ID, timestamp: TIMESTAMP, event: EVENT
    )
    refute_equal without_event, with_event
  end

  def test_build_signature_accepts_hash_argument_and_camel_case_keys
    options = {
      appSecret: APP_SECRET,
      appId: APP_ID,
      timestamp: TIMESTAMP,
      event: EVENT,
      data: GOLDEN_PAYLOAD
    }
    assert_equal GOLDEN_EVENT_DATA, @service.build_signature(options)
    assert @service.verify_signature(options.merge(signature: GOLDEN_EVENT_DATA))
  end

  def test_empty_event_is_treated_as_no_event
    without_event = @service.build_signature(
      app_secret: APP_SECRET, app_id: APP_ID, timestamp: TIMESTAMP
    )
    with_empty_event = @service.build_signature(
      app_secret: APP_SECRET, app_id: APP_ID, timestamp: TIMESTAMP, event: ''
    )
    assert_equal without_event, with_empty_event
  end
end

class OnCallbackTest < Minitest::Test
  include TestSupport

  SDKError = CregisKit::OpenPlatform::SDKError
  SDKErrorCode = CregisKit::OpenPlatform::SDKErrorCode

  def setup
    @service = CregisKit::OpenPlatform::CallbackService.new
    @client = make_client(TestSupport::FakeTransport.new)
  end

  def test_valid_callback_without_event
    data = { 'unitId' => 123, 'orderId' => 'ORD-001' }
    headers = build_headers(data)
    received = nil

    result = @client.on_callback(headers, data) do |payload, event|
      received = [payload, event]
      :handled
    end

    assert_equal [data, nil], received
    assert_equal :handled, result
  end

  def test_valid_callback_with_event_passes_event_name
    data = { 'unitId' => 123, 'txHash' => '0xabc' }
    headers = build_headers(data, event: 'transaction.completed')
    received = nil

    @client.on_callback(headers, data) do |payload, event|
      received = [payload, event]
    end

    assert_equal data, received[0]
    assert_equal 'transaction.completed', received[1]
  end

  def test_accepts_keyword_arguments
    data = { 'unitId' => 1 }
    headers = build_headers(data)
    called = false

    @client.on_callback(headers: headers, body: data) do |_payload, _event|
      called = true
    end

    assert called
  end

  def test_accepts_request_hash
    data = { 'unitId' => 1 }
    headers = build_headers(data)
    called = false

    @client.on_callback({ headers: headers, body: data }) do |_payload, _event|
      called = true
    end

    assert called
  end

  def test_accepts_signature_without_sha256_prefix
    data = { 'unitId' => 1 }
    headers = build_headers(data, prefix: false)
    called = false

    @client.on_callback(headers, data) { called = true }

    assert called
  end

  def test_header_lookup_is_case_insensitive_and_supports_rack_env_keys
    data = { 'unitId' => 1 }
    ts = now_ms
    signature = build_signature(data, timestamp: ts)
    headers = {
      'HTTP_X_APP_ID' => APP_ID,
      'HTTP_X_TIMESTAMP' => ts,
      'HTTP_X_SIGNATURE' => "sha256=#{signature}"
    }
    called = false

    @client.on_callback(headers, data) { called = true }

    assert called
  end

  def test_rejects_invalid_signature
    data = { 'unitId' => 1 }
    headers = build_headers(data, signature: 'invalid')
    error = assert_signature_invalid { @client.on_callback(headers, data) {} }
    assert_includes error.message, 'Invalid callback signature'
  end

  def test_rejects_tampered_body
    ts = now_ms
    original = { 'taskId' => 'TSK-001' }
    tampered = { 'taskId' => 'TSK-999' }
    signature = build_signature(original, timestamp: ts)
    headers = {
      'x-app-id' => APP_ID,
      'x-timestamp' => ts,
      'x-signature' => "sha256=#{signature}"
    }

    assert_signature_invalid { @client.on_callback(headers, tampered) {} }
  end

  def test_rejects_missing_signature_header
    headers = { 'x-app-id' => APP_ID, 'x-timestamp' => now_ms }
    error = assert_signature_invalid { @client.on_callback(headers, {}) {} }
    assert_includes error.message, 'Missing required'
  end

  def test_rejects_missing_timestamp_header
    headers = { 'x-app-id' => APP_ID, 'x-signature' => 'sha256=abc' }
    error = assert_signature_invalid { @client.on_callback(headers, {}) {} }
    assert_includes error.message, 'Missing required'
  end

  def test_rejects_missing_app_id_header
    headers = { 'x-timestamp' => now_ms, 'x-signature' => 'sha256=abc' }
    error = assert_signature_invalid { @client.on_callback(headers, {}) {} }
    assert_includes error.message, 'Missing required'
  end

  def test_rejects_app_id_mismatch
    data = { 'unitId' => 1 }
    headers = build_headers(data, app_id: OTHER_APP_ID)
    error = assert_signature_invalid { @client.on_callback(headers, data) {} }
    assert_includes error.message, 'appId'
  end

  def test_rejects_stale_timestamp
    data = { 'unitId' => 1 }
    stale_ts = ((Time.now.to_f * 1000).to_i - 10 * 60 * 1000).to_s
    headers = build_headers(data, timestamp: stale_ts)
    error = assert_signature_invalid { @client.on_callback(headers, data) {} }
    assert_includes error.message, 'timestamp'
  end

  def test_honours_custom_tolerance_window
    client = make_client(
      TestSupport::FakeTransport.new,
      callback_timestamp_tolerance_ms: 15 * 60 * 1000
    )
    data = { 'unitId' => 1 }
    ten_minutes_ago = ((Time.now.to_f * 1000).to_i - 10 * 60 * 1000).to_s
    headers = build_headers(data, timestamp: ten_minutes_ago)
    called = false

    client.on_callback(headers, data) { called = true }

    assert called
  end

  def test_tolerance_zero_disables_replay_window
    client = make_client(
      TestSupport::FakeTransport.new,
      callback_timestamp_tolerance_ms: 0
    )
    data = { 'unitId' => 1 }
    long_ago = ((Time.now.to_f * 1000).to_i - 24 * 60 * 60 * 1000).to_s
    headers = build_headers(data, timestamp: long_ago)
    called = false

    client.on_callback(headers, data) { called = true }

    assert called
  end

  def test_requires_block
    data = { 'unitId' => 1 }
    headers = build_headers(data)

    assert_raises(ArgumentError) { @client.on_callback(headers, data) }
  end

  private

  def now_ms
    (Time.now.to_f * 1000).to_i.to_s
  end

  def build_signature(data, event: nil, timestamp: nil, app_id: APP_ID)
    @service.build_signature(
      app_secret: APP_SECRET,
      app_id: app_id,
      timestamp: timestamp || now_ms,
      event: event,
      data: data
    )
  end

  def build_headers(data, event: nil, timestamp: nil, app_id: APP_ID, signature: nil, prefix: true)
    ts = timestamp || now_ms
    sig = signature || build_signature(data, event: event, timestamp: ts, app_id: app_id)
    headers = {
      'x-app-id' => app_id,
      'x-timestamp' => ts,
      'x-signature' => prefix ? "sha256=#{sig}" : sig
    }
    headers['x-event'] = event unless event.nil?
    headers
  end

  def assert_signature_invalid(&block)
    error = assert_raises(SDKError, &block)
    assert_equal SDKErrorCode::SIGNATURE_INVALID, error.code
    error
  end
end
