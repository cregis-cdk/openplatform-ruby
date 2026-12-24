# frozen_string_literal: true

require_relative 'test_helper'

class HttpClientTest < Minitest::Test
  include TestSupport

  HttpClient = CregisKit::OpenPlatform::HttpClient
  SDKError = CregisKit::OpenPlatform::SDKError
  SDKErrorCode = CregisKit::OpenPlatform::SDKErrorCode

  def test_unwraps_data_when_code_is_0
    http = make_http(TestSupport::FakeTransport.new([
      json_response('code' => 0, 'message' => 'ok', 'data' => { 'id' => 1 })
    ]))
    assert_equal({ 'id' => 1 }, http.post('/x', {}))
  end

  def test_unwraps_data_when_code_is_200
    http = make_http(TestSupport::FakeTransport.new([
      json_response('code' => 200, 'message' => 'ok', 'data' => [1, 2])
    ]))
    assert_equal [1, 2], http.post('/x', {})
  end

  def test_returns_whole_body_when_data_is_absent
    body = { 'code' => 0, 'message' => 'ok' }
    http = make_http(TestSupport::FakeTransport.new([json_response(body)]))
    assert_equal body, http.post('/x', {})
  end

  def test_returns_nil_when_data_is_null
    http = make_http(TestSupport::FakeTransport.new([
      json_response('code' => 0, 'message' => 'ok', 'data' => nil)
    ]))
    assert_nil http.post('/x', {})
  end

  def test_throws_mapped_error_for_non_success_envelope_code
    http = make_http(TestSupport::FakeTransport.new([
      json_response({ 'code' => 40_001, 'message' => 'missing unitId', 'traceId' => 'trace-9' }, 200)
    ]))

    error = assert_raises(SDKError) { http.post('/x', {}) }
    assert_equal SDKErrorCode::VALIDATION_MISSING_REQUIRED, error.code
    assert_equal 200, error.http_status
    assert_equal 40_001, error.api_code
    assert_equal 'trace-9', error.trace_id
    assert_includes error.message, 'Missing required parameter: missing unitId'
    assert_equal({ 'traceId' => 'trace-9', 'apiCode' => 40_001 }, error.details)
  end

  def test_raises_on_invalid_json_success_body
    http = make_http(TestSupport::FakeTransport.new([FakeResponse.new('200', 'not-json')]))
    error = assert_raises(SDKError) { http.post('/x', {}) }
    assert_equal SDKErrorCode::API_ERROR, error.code
    assert_equal 200, error.http_status
    assert_includes error.message, 'Invalid JSON response'
  end

  def test_raises_on_envelope_missing_code
    http = make_http(TestSupport::FakeTransport.new([json_response('message' => 'oops')]))
    error = assert_raises(SDKError) { http.post('/x', {}) }
    assert_equal SDKErrorCode::API_ERROR, error.code
    assert_includes error.message, 'missing code'
  end

  def test_non_2xx_json_envelope_uses_api_code_mapping
    http = make_http(TestSupport::FakeTransport.new([
      error_response(40_001, 'missing unitId', 400, 'trace-1')
    ]))

    error = assert_raises(SDKError) { http.post('/x', {}) }
    assert_equal SDKErrorCode::VALIDATION_MISSING_REQUIRED, error.code
    assert_equal 400, error.http_status
    assert_equal 40_001, error.api_code
    assert_equal 'trace-1', error.trace_id
  end

  def test_non_2xx_json_envelope_missing_message_defaults_to_unknown_error
    http = make_http(TestSupport::FakeTransport.new([
      json_response({ 'code' => 40_001 }, 400)
    ]))
    error = assert_raises(SDKError) { http.post('/x', {}) }
    assert_equal SDKErrorCode::VALIDATION_MISSING_REQUIRED, error.code
    assert_includes error.message, 'Unknown error'
  end

  def test_maps_http_error_statuses_without_api_envelope
    {
      400 => [SDKErrorCode::API_ERROR, 'Bad request'],
      401 => [SDKErrorCode::API_ERROR, 'Unauthorized'],
      403 => [SDKErrorCode::API_ERROR, 'Forbidden'],
      404 => [SDKErrorCode::API_ERROR, 'Not found'],
      429 => [SDKErrorCode::API_ERROR, 'Rate limit exceeded'],
      500 => [SDKErrorCode::API_SERVER_ERROR, 'Internal server error'],
      502 => [SDKErrorCode::API_SERVER_ERROR, 'Bad gateway'],
      503 => [SDKErrorCode::API_SERVER_ERROR, 'Service unavailable'],
      504 => [SDKErrorCode::API_SERVER_ERROR, 'Gateway timeout'],
      418 => [SDKErrorCode::API_ERROR, 'HTTP 418']
    }.each do |status, (expected_code, expected_message)|
      http = make_http(TestSupport::FakeTransport.new([FakeResponse.new(status.to_s, 'oops')]))
      error = assert_raises(SDKError) { http.post('/x', {}) }
      assert_equal expected_code, error.code, "status #{status}"
      assert_equal expected_message, error.message, "status #{status}"
      assert_equal status, error.http_status
    end
  end

  def test_maps_timeout_transport_error
    transport = TestSupport::FakeTransport.new do |_req|
      raise StandardError, 'request timeout'
    end
    http = make_http(transport)

    error = assert_raises(SDKError) { http.post('/x', {}) }
    assert_equal SDKErrorCode::HTTP_TIMEOUT, error.code
    assert_equal 'Request timeout', error.message
    assert_equal 0, error.http_status
    assert error.retryable?
  end

  def test_maps_network_transport_error
    transport = TestSupport::FakeTransport.new do |_req|
      raise Errno::ECONNREFUSED, 'Connection refused'
    end
    http = make_http(transport)

    error = assert_raises(SDKError) { http.post('/x', {}) }
    assert_equal SDKErrorCode::HTTP_NETWORK_ERROR, error.code
    assert_includes error.message, 'Network error:'
    assert_equal 0, error.http_status
    assert error.retryable?
  end

  def test_does_not_wrap_sdk_errors_from_transport
    transport = TestSupport::FakeTransport.new do |_req|
      raise SDKError.new(SDKErrorCode::API_ERROR, 'already wrapped', 500)
    end
    http = make_http(transport)

    error = assert_raises(SDKError) { http.post('/x', {}) }
    assert_equal 'already wrapped', error.message
  end

  def test_sends_sdk_headers
    transport = TestSupport::FakeTransport.new([ok_response({})])
    http = make_http(transport)
    http.post('/x', { 'a' => 1 })

    headers = transport.last_request[:headers]
    assert_equal 'application/json', headers['Content-Type']
    assert_equal 'cregis-kit/openplatform-ruby/0.1.0 (ruby)', headers['User-Agent']
    assert_equal 'cregis-kit/openplatform-ruby', headers['X-SDK-Name']
    assert_equal '0.1.0', headers['X-SDK-Version']
    assert_equal 'ruby', headers['X-SDK-Language']
  end

  def test_joins_base_url_and_path
    transport = TestSupport::FakeTransport.new([ok_response({}), ok_response({})])
    http = make_http(transport, base_url: 'https://example.test/openplatform/')
    http.post('/api/x', {})
    http.post('api/y', {})

    assert_equal 'https://example.test/openplatform/api/x', transport.requests[0][:url]
    assert_equal 'https://example.test/openplatform/api/y', transport.requests[1][:url]
  end

  def test_serializes_request_body
    transport = TestSupport::FakeTransport.new([ok_response({})])
    http = make_http(transport)
    http.post('/x', { 'basic' => { 'appId' => 'a' }, 'business' => { 'amount' => 100.0 } })

    assert_equal '{"basic":{"appId":"a"},"business":{"amount":100}}', transport.last_request[:body]
  end

  def test_get_and_delete_send_query_params
    transport = TestSupport::FakeTransport.new([ok_response({}), ok_response({})])
    http = make_http(transport)
    http.get('/x', { 'a' => 1, 'b' => 'two' })
    http.delete('/y', { 'c' => 3 })

    assert_equal :get, transport.requests[0][:method]
    assert_equal 'https://custody-sit.cregis.ae/openplatform/x?a=1&b=two', transport.requests[0][:url]
    assert_nil transport.requests[0][:body]
    assert_equal :delete, transport.requests[1][:method]
    assert_equal 'https://custody-sit.cregis.ae/openplatform/y?c=3', transport.requests[1][:url]
  end

  def test_put_sends_body
    transport = TestSupport::FakeTransport.new([ok_response({ 'updated' => true })])
    http = make_http(transport)
    result = http.put('/x', { 'a' => 1 })

    assert_equal({ 'updated' => true }, result)
    assert_equal :put, transport.last_request[:method]
    assert_equal '{"a":1}', transport.last_request[:body]
  end

  def test_default_and_custom_timeout
    transport = TestSupport::FakeTransport.new([ok_response({}), ok_response({})])
    make_http(transport).post('/x', {})
    assert_equal 30, transport.requests[0][:timeout]

    make_http(transport, timeout: 5).post('/x', {})
    assert_equal 5, transport.requests[1][:timeout]
  end

  private

  def make_http(transport, base_url: TestSupport::BASE_URL, timeout: 30, debug: false)
    HttpClient.new(
      base_url: base_url,
      timeout: timeout,
      debug: debug,
      transport: transport
    )
  end
end
