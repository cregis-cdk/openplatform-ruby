# frozen_string_literal: true

require 'net/http'
require 'uri'

module CregisKit
  module OpenPlatform
    module Transports
      # Default HTTP transport backed by Net::HTTP (Ruby stdlib).
      #
      # A transport is any object responding to:
      #
      #   request(method:, url:, headers: {}, body: nil, timeout: nil)
      #
      # and returning an object responding to `code` (HTTP status, string or
      # integer) and `body` (response body string). Tests can inject their own
      # transport via `Client.new(..., transport: fake)`.
      class NetHttp
        REQUEST_CLASSES = {
          get: Net::HTTP::Get,
          post: Net::HTTP::Post,
          put: Net::HTTP::Put,
          delete: Net::HTTP::Delete
        }.freeze

        def request(method:, url:, headers: {}, body: nil, timeout: nil)
          uri = URI.parse(url)
          http = Net::HTTP.new(uri.host, uri.port)
          http.use_ssl = uri.scheme == 'https'

          if timeout && timeout.to_f > 0
            seconds = timeout.to_f
            http.open_timeout = seconds
            http.read_timeout = seconds
            http.write_timeout = seconds if http.respond_to?(:write_timeout=)
          end

          request_class = REQUEST_CLASSES[method.to_sym]
          raise ArgumentError, "Unsupported HTTP method: #{method}" if request_class.nil?

          request = request_class.new(uri.request_uri)
          headers.each { |key, value| request[key.to_s] = value.to_s }
          request.body = body unless body.nil?

          http.request(request)
        end
      end
    end
  end
end
