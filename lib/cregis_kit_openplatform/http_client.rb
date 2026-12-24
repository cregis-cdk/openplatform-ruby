# frozen_string_literal: true

require 'json'
require 'uri'
require_relative 'version'
require_relative 'errors'
require_relative 'json_serializer'
require_relative 'transports/net_http'

module CregisKit
  module OpenPlatform
    # HTTP client for API requests. Wraps the configured transport (Net::HTTP
    # by default), applies SDK identification headers and unwraps the
    # `{ code, message, data, traceId }` response envelope.
    class HttpClient
      STATUS_MESSAGES = {
        400 => 'Bad request',
        401 => 'Unauthorized',
        403 => 'Forbidden',
        404 => 'Not found',
        429 => 'Rate limit exceeded',
        500 => 'Internal server error',
        502 => 'Bad gateway',
        503 => 'Service unavailable',
        504 => 'Gateway timeout'
      }.freeze

      attr_reader :base_url, :timeout, :debug, :transport

      def initialize(base_url:, timeout: 30, debug: false, transport: nil)
        @base_url = base_url.to_s
        @timeout = timeout.nil? ? 30 : timeout
        @debug = debug ? true : false
        @transport = transport || Transports::NetHttp.new
      end

      # Request headers sent on every call.
      def headers
        {
          'Content-Type' => 'application/json',
          'User-Agent' => USER_AGENT,
          'X-SDK-Name' => SDK_NAME,
          'X-SDK-Version' => SDK_VERSION,
          'X-SDK-Language' => SDK_LANGUAGE
        }
      end

      # Send a GET request.
      def get(url, params = nil)
        send_request(:get, url, params: params)
      end

      # Send a POST request.
      def post(url, data = nil)
        send_request(:post, url, body: data)
      end

      # Send a PUT request.
      def put(url, data = nil)
        send_request(:put, url, body: data)
      end

      # Send a DELETE request.
      def delete(url, params = nil)
        send_request(:delete, url, params: params)
      end

      private

      def send_request(method, url, body: nil, params: nil)
        full_url = build_url(url)
        if params && !params.empty?
          query = URI.encode_www_form(params)
          full_url = "#{full_url}?#{query}" unless query.empty?
        end

        request_body = body.nil? ? nil : JsonSerializer.generate(body)
        log_debug("#{method.to_s.upcase} #{full_url}")

        response = @transport.request(
          method: method,
          url: full_url,
          headers: headers,
          body: request_body,
          timeout: @timeout
        )
        handle_response(response)
      rescue SDKError
        raise
      rescue StandardError => e
        raise SDKError.network_error(e)
      end

      def build_url(url)
        "#{@base_url.sub(%r{/+\z}, '')}/#{url.to_s.sub(%r{\A/+}, '')}"
      end

      def handle_response(response)
        status = response.respond_to?(:code) ? response.code.to_i : response.status.to_i
        raw_body = response.respond_to?(:body) ? response.body : nil

        if status >= 200 && status < 300
          parsed = parse_body(raw_body, status)
          unwrap_envelope(parsed, status)
        else
          parsed = try_parse_body(raw_body)
          if parsed.is_a?(Hash) && parsed.key?('code')
            message = parsed['message']
            message = 'Unknown error' if message.nil? || message.to_s.empty?
            raise SDKError.from_api_response(parsed['code'], message, status, parsed['traceId'])
          end

          code = status >= 500 ? SDKErrorCode::API_SERVER_ERROR : SDKErrorCode::API_ERROR
          raise SDKError.new(code, STATUS_MESSAGES[status] || "HTTP #{status}", status)
        end
      end

      def parse_body(raw_body, status)
        return {} if raw_body.nil?
        return raw_body unless raw_body.is_a?(String)
        return {} if raw_body.empty?

        JSON.parse(raw_body)
      rescue JSON::ParserError => e
        raise SDKError.new(SDKErrorCode::API_ERROR, "Invalid JSON response: #{e.message}", status)
      end

      def try_parse_body(raw_body)
        return nil if raw_body.nil?
        return raw_body unless raw_body.is_a?(String)
        return nil if raw_body.empty?

        JSON.parse(raw_body)
      rescue JSON::ParserError
        nil
      end

      def unwrap_envelope(parsed, status)
        unless parsed.is_a?(Hash) && parsed.key?('code')
          raise SDKError.new(SDKErrorCode::API_ERROR, 'Invalid API response: missing code', status)
        end

        code = parsed['code']
        if code == 0 || code == 200
          return parsed['data'] if parsed.key?('data')

          return parsed
        end

        raise SDKError.from_api_response(code, parsed['message'], status, parsed['traceId'])
      end

      def log_debug(message)
        puts "[CregisKit::OpenPlatform] #{message}" if @debug
      end
    end
  end
end
