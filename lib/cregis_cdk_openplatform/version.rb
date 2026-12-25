# frozen_string_literal: true

module CregisCdk
  module OpenPlatform
    VERSION = '0.1.0'

    # SDK identification, kept in one place so the User-Agent and X-SDK-*
    # headers stay in sync with the gemspec.
    SDK_NAME = 'cregis-cdk/openplatform-ruby'
    SDK_VERSION = VERSION
    SDK_LANGUAGE = 'ruby'
    USER_AGENT = "#{SDK_NAME}/#{SDK_VERSION} (#{SDK_LANGUAGE})"
  end
end
