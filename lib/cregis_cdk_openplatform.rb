# frozen_string_literal: true

require_relative 'cregis_cdk_openplatform/version'
require_relative 'cregis_cdk_openplatform/custody_errors'
require_relative 'cregis_cdk_openplatform/sdk_error_code'
require_relative 'cregis_cdk_openplatform/json_serializer'
require_relative 'cregis_cdk_openplatform/errors'
require_relative 'cregis_cdk_openplatform/signature'
require_relative 'cregis_cdk_openplatform/callback_service'
require_relative 'cregis_cdk_openplatform/transports/net_http'
require_relative 'cregis_cdk_openplatform/http_client'
require_relative 'cregis_cdk_openplatform/client'

module CregisCdk
  module OpenPlatform
    # Compatibility aliases for CregisCdkClient.
    Client = CregisCdkClient
    SDK = CregisCdkClient

    class << self
      # True when +error+ carries a custody business code (4xxxx / 300004 / 120042).
      def custody_error?(error)
        error.is_a?(SDKError) && error.custody_error?
      end

      # True when the error is safe to retry from a transport standpoint.
      def retryable_error?(error)
        error.is_a?(SDKError) && error.retryable?
      end

      # Registry entry (CustodyErrorInfo) for a custody error code, or nil.
      def custody_error_info(code)
        CUSTODY_ERROR_INFO[code]
      end
    end
  end
end
