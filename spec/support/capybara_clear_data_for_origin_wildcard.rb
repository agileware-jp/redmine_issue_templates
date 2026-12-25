# frozen_string_literal: true

require 'uri'
require 'capybara'
require 'capybara/selenium/driver'

# https://github.com/teamcapybara/capybara/issues/2865 への対応
# capybaraでこの問題が修正されたバージョンがリリースされれば不要になる
#
# Chrome 158以降では Storage.clearDataForOrigin の origin に '*' を指定できなくなったため，
# https://github.com/teamcapybara/capybara/blob/3.40.0/lib/capybara/selenium/driver_specializations/chrome_driver.rb#L54 の
# Capybara::Selenium::Driver::ChromeDriver#reset! で以下のエラーが発生する．
#
#   Selenium::WebDriver::Error::InvalidArgumentError:
#     invalid argument: * is not a valid URL
#
# このエラーが発生した場合は，以下で代替する．
# - cookies: Network.clearBrowserCookies で全originのcookieを削除する
# - local_storage: テスト対象のアプリケーションのoriginに対して Storage.clearDataForOrigin を実行する
module CapybaraClearDataForOriginWildcard
  module ChromeDriverPatch
    private

    def execute_cdp(cmd, params = {})
      super
    rescue Selenium::WebDriver::Error::InvalidArgumentError => e
      raise unless cmd == 'Storage.clearDataForOrigin' &&
                   params[:origin] == '*' &&
                   e.message.include?('is not a valid URL')

      clear_data_for_all_known_origins(params[:storageTypes].to_s.split(','))
    end

    def clear_data_for_all_known_origins(storage_types)
      execute_cdp('Network.clearBrowserCookies') if storage_types.include?('cookies')

      other_types = storage_types - ['cookies']
      return if other_types.empty?

      CapybaraClearDataForOriginWildcard.known_origins.each do |origin|
        execute_cdp('Storage.clearDataForOrigin', origin: origin, storageTypes: other_types.join(','))
      end
    end
  end

  def self.known_origins
    urls = [Capybara.app_host]
    session = Capybara.current_session
    urls << session.server.base_url if session.server
    urls.compact.map { |url| to_origin(url) }.compact.uniq
  end

  def self.to_origin(url)
    uri = URI.parse(url)
    return nil if uri.scheme.nil? || uri.host.nil?

    origin = "#{uri.scheme}://#{uri.host}"
    origin += ":#{uri.port}" if uri.port && uri.port != uri.default_port
    origin
  rescue URI::InvalidURIError
    nil
  end
end

Capybara::Selenium::Driver::ChromeDriver.prepend(CapybaraClearDataForOriginWildcard::ChromeDriverPatch)
