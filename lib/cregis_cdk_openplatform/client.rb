# frozen_string_literal: true

require_relative 'version'
require_relative 'errors'
require_relative 'signature'
require_relative 'callback_service'
require_relative 'http_client'

module CregisCdk
  module OpenPlatform
    # Cregis OpenPlatform Ruby SDK client.
    #
    #   client = CregisCdk::OpenPlatform::CregisCdkClient.new(
    #     base_url: 'https://custody-sit.cregis.ae/openplatform',
    #     app_id: '00000000-0000-4000-8000-000000000000',
    #     app_secret: 'your-app-secret'
    #   )
    #
    # All request payloads use the API's camelCase field names and may be
    # passed as a Hash with symbol or string keys. Responses are returned as
    # Hashes with string keys mirroring the response JSON.
    class CregisCdkClient
      # Request timeout in seconds.
      DEFAULT_TIMEOUT = 30

      # Default allowed clock skew for callback X-Timestamp, in milliseconds.
      DEFAULT_CALLBACK_TIMESTAMP_TOLERANCE_MS = 5 * 60 * 1000

      # Characters allowed unescaped by encodeURIComponent.
      URI_COMPONENT_UNRESERVED = /[^A-Za-z0-9\-_.!~*'()]/.freeze

      attr_reader :base_url, :app_id, :timeout, :debug,
                  :callback_timestamp_tolerance_ms, :http_client, :transport

      def initialize(options = nil, base_url: nil, app_id: nil, app_secret: nil,
                     timeout: nil, debug: nil, callback_timestamp_tolerance_ms: nil,
                     transport: nil)
        merged = {}
        if options.is_a?(Hash)
          options.each do |key, value|
            merged[normalize_option_key(key)] = value
          end
        end
        merged[:base_url] = base_url unless base_url.nil?
        merged[:app_id] = app_id unless app_id.nil?
        merged[:app_secret] = app_secret unless app_secret.nil?
        merged[:timeout] = timeout unless timeout.nil?
        merged[:debug] = debug unless debug.nil?
        unless callback_timestamp_tolerance_ms.nil?
          merged[:callback_timestamp_tolerance_ms] = callback_timestamp_tolerance_ms
        end
        merged[:transport] = transport unless transport.nil?

        @base_url = merged[:base_url]
        @app_id = merged[:app_id]
        @app_secret = merged[:app_secret]
        validate_config!

        @timeout = merged[:timeout].nil? ? DEFAULT_TIMEOUT : merged[:timeout]
        @debug = merged[:debug] ? true : false
        tolerance = merged[:callback_timestamp_tolerance_ms]
        @callback_timestamp_tolerance_ms =
          tolerance.nil? ? DEFAULT_CALLBACK_TIMESTAMP_TOLERANCE_MS : tolerance
        @transport = merged[:transport] || Transports::NetHttp.new
        @callback_service = CallbackService.new
        @http_client = HttpClient.new(
          base_url: @base_url,
          timeout: @timeout,
          debug: @debug,
          transport: @transport
        )
      end

      # Public (non-secret) configuration.
      def config
        {
          base_url: @base_url,
          app_id: @app_id,
          timeout: @timeout,
          debug: @debug
        }
      end
      alias get_config config

      # ================= OAuth / Authorization =================

      # Get the authorization URL for the OAuth flow.
      # POST /api/thirdparty/oauth/authorizeUrl (Basic signature)
      #
      # +params+ keys: `permissions`, `state`, optional `callback`, optional `token`.
      # The legacy `redirectUri` field is ignored (the callback URL travels in `callback`).
      def get_authorization_url(params)
        business = {}
        %w[permissions state callback token].each do |key|
          value = lookup_camel(params, key)
          business[key] = value unless value.nil?
        end
        post_with_basic_signature('/api/thirdparty/oauth/authorizeUrl', business)
      end

      # ================= Treasury Unit =================

      # Create a treasury unit.
      # POST /api/thirdparty/treasury/create (Resource signature)
      def create_treasury_unit(authorization_id, request)
        post_with_resource_signature('/api/thirdparty/treasury/create', authorization_id, request)
      end

      # Create a custom treasury unit.
      # POST /api/thirdparty/treasury/create-custom (Resource signature)
      def create_custom_unit(authorization_id, request)
        post_with_resource_signature('/api/thirdparty/treasury/create-custom', authorization_id, request)
      end

      # List treasury units.
      # POST /api/thirdparty/treasury/list (Resource signature)
      #
      # +options+ may contain `pageSize`, `pageNum`, `sortFields`
      # (snake_case variants `page_size`, `page_num`, `sort_fields` are accepted).
      def list_treasury_units(authorization_id, options = {})
        business = {}
        page_size = lookup_camel(options, 'pageSize')
        page_num = lookup_camel(options, 'pageNum')
        sort_fields = lookup_camel(options, 'sortFields')
        business['pageSize'] = page_size if js_truthy?(page_size)
        business['pageNum'] = page_num if js_truthy?(page_num)
        business['sortFields'] = sort_fields if js_truthy?(sort_fields)
        post_with_resource_signature('/api/thirdparty/treasury/list', authorization_id, business)
      end

      # Get treasury unit addresses.
      # POST /api/thirdparty/treasury/address (Resource signature)
      def get_treasury_unit_address(authorization_id, request)
        post_with_resource_signature('/api/thirdparty/treasury/address', authorization_id, request)
      end

      # Get unit addresses by account id.
      # POST /api/thirdparty/treasury/address-by-account/{cusAccountId} (Resource signature)
      def get_unit_address_by_account(authorization_id, cus_account_id, request = {})
        post_with_resource_signature(
          "/api/thirdparty/treasury/address-by-account/#{cus_account_id}",
          authorization_id,
          request
        )
      end

      # Pooling: sweep funds to the primary account.
      # POST /api/thirdparty/treasury/pooling (Resource signature)
      def pooling(authorization_id, request)
        post_with_resource_signature('/api/thirdparty/treasury/pooling', authorization_id, request)
      end

      # List accounts of a treasury unit.
      # POST /api/thirdparty/treasury/list-unit-account/{unitId} (Resource signature)
      def list_unit_account(authorization_id, unit_id)
        post_with_resource_signature(
          "/api/thirdparty/treasury/list-unit-account/#{unit_id}",
          authorization_id,
          {}
        )
      end

      # Create unit addresses by unit account type.
      # POST /api/thirdparty/treasury/create-unit-address/{unitId}/{accountType}/{network}/{coinId}/{number}
      #
      # +request+ keys: `unitId`, `accountType`, `network`, `coinId`, `number`.
      def create_unit_address(authorization_id, request)
        unit_id = lookup_camel(request, 'unitId')
        account_type = lookup_camel(request, 'accountType')
        network = lookup_camel(request, 'network')
        coin_id = lookup_camel(request, 'coinId')
        number = lookup_camel(request, 'number')
        segments = [unit_id, account_type, network, coin_id, number].map do |value|
          encode_uri_component(value.to_s)
        end
        post_with_resource_signature(
          "/api/thirdparty/treasury/create-unit-address/#{segments.join('/')}",
          authorization_id,
          {}
        )
      end

      # Create unit addresses by account id.
      # POST /api/thirdparty/treasury/create-unit-address-by-account/{cusAccountId}/{number}
      def create_unit_address_by_account(authorization_id, cus_account_id, number)
        post_with_resource_signature(
          "/api/thirdparty/treasury/create-unit-address-by-account/#{cus_account_id}/#{number}",
          authorization_id,
          {}
        )
      end

      # ================= Merchant / User / Board =================

      # Register a merchant enterprise.
      # POST /api/thirdparty/merchant/register
      #
      # When +authorization_id+ is provided the request is signed with the
      # resource signature (the gateway derives resourceKey from that
      # authorization record); otherwise the Basic signature is used.
      def register_merchant(request, authorization_id = nil)
        if js_truthy?(authorization_id)
          post_with_resource_signature('/api/thirdparty/merchant/register', authorization_id, request)
        else
          post_with_basic_signature('/api/thirdparty/merchant/register', request)
        end
      end

      # Add a user.
      # POST /api/thirdparty/user/add (Resource signature)
      def add_user(authorization_id, request)
        post_with_resource_signature('/api/thirdparty/user/add', authorization_id, request)
      end

      # Initialize the guardian board.
      # POST /api/thirdparty/board/init (Resource signature)
      def init_board(authorization_id, request)
        post_with_resource_signature('/api/thirdparty/board/init', authorization_id, request)
      end

      # Update an existing board (returns the resulting audit task).
      # POST /api/thirdparty/board/update (Resource signature)
      def update_board(authorization_id, request)
        post_with_resource_signature('/api/thirdparty/board/update', authorization_id, request)
      end

      # ================= Coins / Rules =================

      # Add coins to the unit.
      # POST /api/thirdparty/treasury/add-coins (Resource signature)
      def add_coins(authorization_id, request)
        post_with_resource_signature('/api/thirdparty/treasury/add-coins', authorization_id, request)
      end

      # Update fund control rules (returns an audit task).
      # POST /api/thirdparty/treasury/fund-control-update (Resource signature)
      def update_fund_control(authorization_id, request)
        post_with_resource_signature('/api/thirdparty/treasury/fund-control-update', authorization_id, request)
      end

      # Update whitelist (returns an audit task).
      # POST /api/thirdparty/treasury/whitelist-update (Resource signature)
      def update_whitelist(authorization_id, request)
        post_with_resource_signature('/api/thirdparty/treasury/whitelist-update', authorization_id, request)
      end

      # ================= Payout =================

      # Create a payout order (returns an audit task).
      # POST /api/thirdparty/treasury/payout (Resource signature)
      def create_payout(authorization_id, request)
        post_with_resource_signature('/api/thirdparty/treasury/payout', authorization_id, request)
      end

      # List transfer-out orders.
      # POST /api/thirdparty/treasury/transfer-out-orders (Resource signature)
      def list_transfer_out_orders(authorization_id, options = {})
        post_with_resource_signature(
          '/api/thirdparty/treasury/transfer-out-orders',
          authorization_id,
          build_pagination_business(options)
        )
      end

      # List transfer-in orders.
      # POST /api/thirdparty/treasury/transfer-in-orders (Resource signature)
      def list_transfer_in_orders(authorization_id, options = {})
        post_with_resource_signature(
          '/api/thirdparty/treasury/transfer-in-orders',
          authorization_id,
          build_pagination_business(options)
        )
      end

      # ================= Signature Tasks =================

      # Submit a task approval / rejection.
      # POST /api/thirdparty/treasury/submit-task/{taskId} (Resource signature)
      def submit_task(authorization_id, task_id, request)
        post_with_resource_signature(
          "/api/thirdparty/treasury/submit-task/#{task_id}",
          authorization_id,
          request
        )
      end

      # List audit tasks.
      # POST /api/thirdparty/treasury/tasks (Resource signature)
      #
      # +options+ may contain `pageNum`, `pageSize`, `businessId`, `taskType`,
      # `taskId`, `state` (snake_case variants accepted).
      def list_tasks(authorization_id, options = {})
        business = {}
        %w[pageNum pageSize businessId taskType taskId state].each do |key|
          value = lookup_camel(options, key)
          business[key] = value unless value.nil?
        end
        post_with_resource_signature('/api/thirdparty/treasury/tasks', authorization_id, business)
      end

      # Get audit task detail (plain array response).
      # POST /api/thirdparty/task/detail (Resource signature)
      #
      # +query+ keys: `businessId`, `taskType`.
      def get_task_detail(authorization_id, query)
        business = {}
        %w[businessId taskType].each do |key|
          value = lookup_camel(query, key)
          business[key] = value unless value.nil?
        end
        post_with_resource_signature('/api/thirdparty/task/detail', authorization_id, business)
      end

      # ================= Transactions =================

      # List activities.
      # POST /api/thirdparty/treasury/activities (Resource signature)
      def list_activities(authorization_id, options = {})
        post_with_resource_signature(
          '/api/thirdparty/treasury/activities',
          authorization_id,
          build_pagination_business(options)
        )
      end

      # List account-level fund records.
      # POST /api/thirdparty/treasury/fund-records (Resource signature)
      def list_fund_records(authorization_id, options = {})
        post_with_resource_signature(
          '/api/thirdparty/treasury/fund-records',
          authorization_id,
          build_pagination_business(options)
        )
      end

      # List unit-level fund records.
      # POST /api/thirdparty/treasury/unit-fund-records (Resource signature)
      def list_unit_fund_records(authorization_id, options = {})
        post_with_resource_signature(
          '/api/thirdparty/treasury/unit-fund-records',
          authorization_id,
          build_pagination_business(options)
        )
      end

      # ================= Callback Verification =================

      # Verify a callback and invoke the handler.
      #
      # Usage:
      #   client.on_callback(headers, body) { |payload, event| ... }
      #   client.on_callback(headers: headers, body: body) { |payload, event| ... }
      #   client.on_callback({ headers: headers, body: body }) { |payload, event| ... }
      #
      # Defences applied before the handler runs:
      # * `X-App-Id` must match the configured app_id
      # * `X-Timestamp` (ms) must be within `callback_timestamp_tolerance_ms`
      # * the HMAC-SHA256 signature must verify over the parsed body
      #
      # Raises SDKError (SIGNATURE_INVALID) if any check fails.
      def on_callback(*args, &block)
        raise ArgumentError, 'callback block is required' unless block

        headers, body = extract_callback_arguments(args)
        event = verify_callback!(headers, body)
        block.call(body, event)
      end

      private

      def validate_config!
        if blank_value?(@base_url)
          raise SDKError.config_error(SDKErrorCode::CONFIG_MISSING_BASE_URL, 'baseUrl is required')
        end
        if blank_value?(@app_id)
          raise SDKError.config_error(SDKErrorCode::CONFIG_MISSING_APP_ID, 'appId is required')
        end
        unless Signature.valid_uuid?(@app_id)
          raise SDKError.config_error(SDKErrorCode::CONFIG_INVALID_APP_ID, 'appId must be a valid UUID')
        end
        if blank_value?(@app_secret)
          raise SDKError.config_error(SDKErrorCode::CONFIG_MISSING_APP_SECRET, 'appSecret is required')
        end
      end

      def blank_value?(value)
        value.nil? || value == false || (value.respond_to?(:empty?) && value.empty?)
      end

      def normalize_option_key(key)
        key.to_s.gsub(/([a-z\d])([A-Z])/) do
          "#{Regexp.last_match(1)}_#{Regexp.last_match(2).downcase}"
        end.downcase.to_sym
      end

      # Look up a camelCase API field in a Hash; accepts snake_case aliases
      # and both symbol and string keys.
      def lookup_camel(hash, camel)
        return nil unless hash.is_a?(Hash)

        snake = camel.gsub(/([a-z\d])([A-Z])/) do
          "#{Regexp.last_match(1)}_#{Regexp.last_match(2).downcase}"
        end
        [camel, camel.to_s, camel.to_sym, snake, snake.to_sym].each do |key|
          return hash[key] if hash.key?(key)
        end
        nil
      end

      # JavaScript truthiness (nil, false, 0, '', NaN are falsy).
      def js_truthy?(value)
        return false if value.nil? || value == false
        return false if value.is_a?(String) && value.empty?
        return false if value.is_a?(Numeric) && value == 0
        return false if value.is_a?(Float) && value.nan?

        true
      end

      def build_pagination_business(options)
        business = {}
        page_index = lookup_camel(options, 'pageIndex')
        page_size = lookup_camel(options, 'pageSize')
        sort_fields = lookup_camel(options, 'sortFields')
        query_list = lookup_camel(options, 'queryList')
        business['pageIndex'] = page_index unless page_index.nil?
        business['pageSize'] = page_size if js_truthy?(page_size)
        business['sortFields'] = sort_fields if js_truthy?(sort_fields)
        business['queryList'] = query_list if js_truthy?(query_list)
        business
      end

      def post_with_basic_signature(path, business)
        basic = Signature.build_basic_info(
          app_id: @app_id,
          app_secret: @app_secret,
          timestamp: Signature.get_timestamp,
          nonce: Signature.generate_nonce,
          business: business
        )
        @http_client.post(path, { 'basic' => basic, 'business' => business })
      end

      def post_with_resource_signature(path, authorization_id, business)
        basic = Signature.build_basic_info_with_authorization(
          app_id: @app_id,
          app_secret: @app_secret,
          authorization_id: authorization_id,
          timestamp: Signature.get_timestamp,
          nonce: Signature.generate_nonce,
          business: business
        )
        @http_client.post(path, { 'basic' => basic, 'business' => business })
      end

      def encode_uri_component(value)
        value.to_s.gsub(URI_COMPONENT_UNRESERVED) do |char|
          char.bytes.map { |byte| format('%%%02X', byte) }.join
        end
      end

      # ================= Callback helpers =================

      def extract_callback_arguments(args)
        if args.length == 2
          [args[0] || {}, args[1]]
        elsif args.length == 1 && args[0].is_a?(Hash) && key_present?(args[0], 'headers')
          request = args[0]
          [fetch_key(request, 'headers') || {}, fetch_key(request, 'body')]
        else
          raise ArgumentError,
                'on_callback expects (headers, body), headers:/body: keywords, ' \
                'or a { headers:, body: } hash'
        end
      end

      def key_present?(hash, key)
        hash.key?(key) || hash.key?(key.to_sym)
      end

      def fetch_key(hash, key)
        return hash[key] if hash.key?(key)

        hash[key.to_sym]
      end

      def verify_callback!(headers, body)
        signature_header = header_value(headers, 'x-signature')
        timestamp = header_value(headers, 'x-timestamp')
        callback_app_id = header_value(headers, 'x-app-id')
        event = header_value(headers, 'x-event')

        signature = signature_header.nil? ? nil : signature_header.to_s.sub(/\Asha256=/, '')
        if signature.nil? || signature.empty? ||
           timestamp.nil? || timestamp.to_s.empty? ||
           callback_app_id.nil? || callback_app_id.to_s.empty?
          raise SDKError.new(
            SDKErrorCode::SIGNATURE_INVALID,
            'Missing required signature, timestamp or appId headers'
          )
        end

        if callback_app_id.to_s != @app_id.to_s
          raise SDKError.new(
            SDKErrorCode::SIGNATURE_INVALID,
            'Callback appId does not match the configured appId'
          )
        end

        tolerance = @callback_timestamp_tolerance_ms.to_f
        if tolerance > 0
          ts = parse_timestamp(timestamp)
          now_ms = (Time.now.to_f * 1000).to_i
          if ts.nil? || !ts.finite? || (now_ms - ts).abs > tolerance
            raise SDKError.new(
              SDKErrorCode::SIGNATURE_INVALID,
              'Callback timestamp outside the allowed window'
            )
          end
        end

        valid = @callback_service.verify_signature(
          app_secret: @app_secret,
          app_id: callback_app_id.to_s,
          event: event,
          timestamp: timestamp.to_s,
          signature: signature,
          data: body
        )
        unless valid
          raise SDKError.new(SDKErrorCode::SIGNATURE_INVALID, 'Invalid callback signature')
        end

        if @debug
          puts "[CregisCdk::OpenPlatform] Callback verified: event=#{event.inspect} timestamp=#{timestamp}"
        end
        event
      end

      def parse_timestamp(value)
        Float(value.to_s)
      rescue ArgumentError, TypeError
        nil
      end

      # Case-insensitive header lookup; also accepts Rack-style env keys
      # (HTTP_X_SIGNATURE / HTTP_X_TIMESTAMP / ...).
      def header_value(headers, name)
        return nil if headers.nil?

        target = name.to_s.downcase
        headers.each do |key, value|
          normalized = key.to_s.downcase.tr('_', '-').sub(/\Ahttp-/, '')
          next unless normalized == target

          return value.is_a?(Array) ? value.first : value
        end
        nil
      end
    end
  end
end
