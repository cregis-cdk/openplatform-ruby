# frozen_string_literal: true

$LOAD_PATH.unshift File.expand_path('../lib', __dir__)

require 'minitest/autorun'
require 'json'

require 'cregis_cdk_openplatform'

module TestSupport
  APP_ID = '00000000-0000-4000-8000-000000000000'
  APP_SECRET = 'test-app-secret'
  AUTHORIZATION_ID = '11111111-1111-4111-8111-111111111111'
  OTHER_APP_ID = '22222222-2222-4222-8222-222222222222'
  BASE_URL = 'https://custody-sit.cregis.ae/openplatform'

  FakeResponse = Struct.new(:code, :body)

  # In-memory transport used to drive HttpClient / Client without any network.
  class FakeTransport
    attr_reader :requests

    def initialize(responses = nil, &handler)
      @responses =
        case responses
        when nil then []
        when Array then responses.dup
        else [responses]
        end
      @handler = handler
      @requests = []
    end

    def request(method:, url:, headers: {}, body: nil, timeout: nil)
      record = {
        method: method,
        url: url,
        headers: headers,
        body: body,
        timeout: timeout
      }
      @requests << record
      return @handler.call(record) if @handler

      response = @responses.shift
      response ||= FakeResponse.new('200', JSON.generate('code' => 0, 'message' => 'ok', 'data' => {}))
      response
    end

    def last_request
      @requests.last
    end
  end

  def json_response(payload, status = 200)
    FakeResponse.new(status.to_s, JSON.generate(payload))
  end

  def ok_response(data = {})
    json_response('code' => 200, 'message' => 'ok', 'data' => data)
  end

  def error_response(code, message, status = 400, trace_id = nil)
    payload = { 'code' => code, 'message' => message }
    payload['traceId'] = trace_id unless trace_id.nil?
    json_response(payload, status)
  end

  def make_client(transport, options = {})
    config = {
      base_url: BASE_URL,
      app_id: APP_ID,
      app_secret: APP_SECRET,
      transport: transport
    }.merge(options)
    CregisCdk::OpenPlatform::CregisCdkClient.new(config)
  end

  def parse_body(request)
    return nil if request[:body].nil?

    JSON.parse(request[:body])
  end
end
