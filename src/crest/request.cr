require "../crest"

module Crest
  # A class that used to make the requests
  # The result of a `Crest::Request` is a `Crest::Response` object.
  #
  # Simple example:
  #
  # ```
  # request = Crest::Request.new(:post, "http://httpbin.org/post", {"age" => 27}, params: {:name => "Kurt"})
  # request.execute
  #
  # Crest::Request.execute(:post, "http://httpbin.org/post", {"age" => 27}, json: true)
  #
  # Crest::Request.post("http://httpbin.org/post", {"age" => 27}, json: true)
  # ```
  #
  # Block style:
  #
  # ```
  # request = Crest::Request.new(:get, "http://httpbin.org/get") do |request|
  #   request.headers.add("foo", "bar")
  #   request.user = "username"
  #   request.password = "password"
  # end
  #
  # response = request.execute
  # ```
  #
  # Mandatory parameters:
  # - `method`
  # - `url`
  #
  # Optional parameters:
  # - `headers` a hash containing the request headers
  # - `cookies` a hash containing the request cookies
  # - `form` a hash containing form data (or a raw string)
  # - `params` a hash that represent query params (or a raw string) - a string separated from the preceding part by a question mark (?)
  #    and a sequence of attribute–value pairs separated by a delimiter (&).
  # - `params_encoder` params encoder (default to `Crest::FlatParamsEncoder`)
  # - `auth` access authentication method `basic` or `digest` (default to `basic`)
  # - `user` and `password` for authentication
  # - `tls` configuring TLS settings
  # - `p_addr`, `p_port`, `p_user`, `p_pass` for proxy
  # - `json` make a JSON request with the appropriate HTTP headers (default to `false`)
  # - `multipart` make a multipart request with the appropriate HTTP headers even if not sending a file (default to `false`)
  # - `stream_multipart` stream multipart request body to reduce memory usage (default to `false`)
  # - `user_agent` set "User-Agent" HTTP header (default to `Crest::USER_AGENT`)
  # - `max_redirects` maximum number of redirects (default to `10`)
  # - `logging` enable logging (default to `false`)
  # - `logger` set logger (default to `Crest::CommonLogger`)
  # - `handle_errors` error handling (default to `true`)
  # - `close_connection` close the connection after request is completed (default to `true`)
  # - `http_client` instance of `HTTP::Client`
  # - `read_timeout` read timeout (default to `nil`)
  # - `write_timeout` write timeout (default to `nil`)
  # - `connect_timeout` connect timeout (default to `nil`)
  class Request
    @method : String
    @url : String
    @tls : OpenSSL::SSL::Context::Client?
    @http_client : HTTP::Client
    @http_request : HTTP::Request
    @headers : HTTP::Headers
    @cookies : HTTP::Cookies
    @form_data : String | Bytes | IO?
    @max_redirects : Int32
    @auth : String
    @user : String?
    @password : String?
    @proxy : HTTP::Proxy::Client?
    @p_addr : String?
    @p_port : Int32?
    @p_user : String?
    @p_pass : String?
    @json : Bool
    @multipart : Bool
    @stream_multipart : Bool
    @user_agent : String?
    @logger : Crest::Logger
    @logging : Bool
    @handle_errors : Bool
    @close_connection : Bool
    @read_timeout : Time::Span?
    @write_timeout : Time::Span?
    @connect_timeout : Time::Span?
    @cookie_jar : HTTP::CookieJar?
    @redirect_cookie_jar : HTTP::CookieJar
    @generated_cookie_header : String?
    @stream_multipart_params : Array(Tuple(String, Crest::ParamsValue))?

    getter http_client, http_request, method, url, tls, form_data, headers, cookies,
      max_redirects, logging, logger, handle_errors, close_connection,
      auth, proxy, p_addr, p_port, p_user, p_pass, json, multipart, user_agent,
      stream_multipart,
      read_timeout, write_timeout, connect_timeout, params_encoder, cookie_jar,
      redirect_cookie_jar

    property redirection_history, user, password

    delegate host, port, tls?, close, to: @http_client

    def self.execute(method, url, form = {} of String => String, **args) : Crest::Response
      request = new(method, url, form, **args)
      request.execute
    end

    def self.execute(method, url, form = {} of String => String, **args, &block : Crest::Response ->) : Nil
      request = new(method, url, form, **args)
      request.execute(&block)
    end

    def initialize(
      method : Symbol,
      @url : String,
      form = {} of String => String,
      *,
      headers = {} of String => String,
      cookies = {} of String => String,
      @cookie_jar : HTTP::CookieJar? = nil,
      @redirect_cookie_jar : HTTP::CookieJar = HTTP::CookieJar.new(HTTP::DefaultCookiePolicy.new(strict_domain: true)),
      params = {} of String => String,
      @max_redirects : Int32 = 10,
      @params_encoder : Crest::ParamsEncoder.class = Crest::FlatParamsEncoder,
      @user_agent : String? = nil,
      @json : Bool = false,
      @multipart : Bool = false,
      @stream_multipart : Bool = false,
      @tls : OpenSSL::SSL::Context::Client? = nil,
      http_client : HTTP::Client? = nil,
      @auth : String = "basic",
      @user : String? = nil,
      @password : String? = nil,
      @p_addr : String? = nil,
      @p_port : Int32? = nil,
      @p_user : String? = nil,
      @p_pass : String? = nil,
      @logger : Crest::Logger = Crest::CommonLogger.new,
      @logging : Bool = false,
      @handle_errors : Bool = true,
      @close_connection : Bool = true,
      @read_timeout : Time::Span? = nil,
      @write_timeout : Time::Span? = nil,
      @connect_timeout : Time::Span? = nil,
      &
    )
      @method = parse_verb(method)
      @headers = HTTP::Headers.new
      @cookies = HTTP::Cookies.new
      @redirection_history = [] of Crest::Response

      set_headers!(headers)
      set_cookies!(cookies) unless cookies.empty?
      generate_form_data!(form) if form

      unless params.empty?
        @url = url + process_url_params(params)
      end

      @http_client = http_client || new_http_client

      @http_request = new_http_request(@method, @url, @headers, @form_data)

      set_proxy!(@p_addr, @p_port, @p_user, @p_pass)
      set_timeouts!

      yield self

      add_request_cookies_to_redirect_jar
      add_request_cookie_header
    end

    # When block is not given.
    def initialize(method : Symbol, url : String, form = {} of String => String, **args)
      initialize(method, url, form, **args) { }
    end

    {% for method in Crest::HTTP_METHODS %}
      # Execute a {{ method.id.upcase }} request and and yields the `Crest::Response` to the block.
      #
      # ```
      # Crest::Request.{{ method.id }}("http://httpbin.org/{{ method.id }}") do |resp|
      #   while line = resp.body_io.gets
      #     puts line
      #   end
      # end
      # ```
      def self.{{ method.id }}(url : String, form = {} of String => String, **args, &block : Crest::Response ->) : Nil
        request = Request.new(:{{ method.id }}, url, form, **args)

        request.execute(&block)
      end

      # Execute a {{ method.id.upcase }} request and returns a `Crest::Response`.
      #
      # ```
      # Crest::Request.{{ method.id }}("http://httpbin.org/{{ method.id }}")
      # ```
      def self.{{ method.id }}(url : String, form = {} of String => String, **args) : Crest::Response
        request = Request.new(:{{ method.id }}, url, form, **args)

        request.execute
      end
    {% end %}

    # Execute HTTP request
    def execute : Crest::Response
      @proxy.try { |proxy| @http_client.proxy = proxy }
      authenticate!
      @logger.request(self) if @logging

      @http_request = new_http_request(@method, @url, request_headers, @form_data)

      http_response = @http_client.exec(@http_request)

      process_result(http_response)
    ensure
      @http_client.close if @close_connection
    end

    # Execute streaming HTTP request
    def execute(&block : Crest::Response ->) : Nil
      @proxy.try { |proxy| @http_client.proxy = proxy }
      authenticate!
      @logger.request(self) if @logging

      @http_request = new_http_request(@method, @url, request_headers, @form_data)

      @http_client.exec(@http_request) do |http_response|
        response = process_result(http_response, &block)

        if response
          yield response
        end
      end
    ensure
      @http_client.close if @close_connection
    end

    def closed?
      http_client.@io ? false : true
    end

    private def process_result(http_client_res) : Crest::Response
      @redirect_cookie_jar.extract(http_client_res.headers, @url)
      @cookie_jar.try(&.extract(http_client_res.headers, @url))
      response = Response.new(http_client_res, self)
      logger.response(response) if logging
      response.return!
    end

    private def process_result(http_client_res, &block : Crest::Response ->)
      @redirect_cookie_jar.extract(http_client_res.headers, @url)
      @cookie_jar.try(&.extract(http_client_res.headers, @url))
      response = Response.new(http_client_res, self)
      logger.response(response) if logging
      response.return!(&block)
    end

    # Convert `Request` object to cURL command
    def to_curl
      Crest::Curlify.to_curl(self)
    end

    private def new_http_client : HTTP::Client
      uri = URI.parse(@url)
      uri = normalize_uri(uri)

      if uri.scheme == "https"
        HTTP::Client.new(uri, tls: @tls)
      else
        HTTP::Client.new(uri)
      end
    end

    private def new_http_request(method, url, headers, body) : HTTP::Request
      resource = URI.parse(url).request_target

      HTTP::Request.new(method, resource, headers, body).tap do |request|
        # Set default headers
        request.headers["Accept"] ||= @json ? "application/json" : "*/*"
        request.headers["Host"] ||= host_header
        request.headers["User-Agent"] ||= Crest::USER_AGENT
      end
    end

    # Normalizes a `uri` using the Punycode algorithm as necessary.
    # To support IDN (https://en.wikipedia.org/wiki/Internationalized_domain_name)
    # The result will be `uri` with a ASCII-only host.
    private def normalize_uri(uri : URI) : URI
      if hostname = uri.host
        return uri if hostname.ascii_only?

        uri.host = URI::Punycode.to_ascii(hostname)
      end

      uri
    end

    private def host_header
      if (tls? && port != 443) || (!tls? && port != 80)
        "#{host}:#{port}"
      else
        host
      end
    end

    private def parse_verb(method : String | Symbol) : String
      method.to_s.upcase
    end

    private def multipart?(form : Hash) : Bool
      @params_encoder.flatten_params(form).any?(&.[1].is_a?(IO)) || @multipart == true
    end

    private def form_class(form : Hash)
      if @json
        Crest::JSONForm
      elsif multipart?(form)
        @stream_multipart ? Crest::StreamDataForm : Crest::DataForm
      else
        Crest::UrlencodedForm
      end
    end

    private def generate_form_data!(form : Hash) : String | Bytes | IO?
      return if form.empty?

      generated_form =
        if @stream_multipart && multipart?(form)
          stream_multipart_params = @params_encoder.flatten_params(form)
          @stream_multipart_params = stream_multipart_params
          Crest::StreamDataForm.generate(stream_multipart_params, @params_encoder)
        else
          form_class(form).generate(form, @params_encoder)
        end

      @headers["Content-Type"] = generated_form.content_type
      @form_data = generated_form.form_data
    end

    private def generate_form_data!(form : String | Bytes | IO) : String | Bytes | IO?
      @form_data = form
    end

    protected def form_data_for_redirect
      stream_multipart_params = @stream_multipart_params
      return @form_data unless stream_multipart_params

      rewind_stream_multipart_params
      generated_form = Crest::StreamDataForm.generate(stream_multipart_params, @params_encoder)

      @headers["Content-Type"] = generated_form.content_type
      generated_form.form_data
    end

    private def rewind_stream_multipart_params
      @stream_multipart_params.try do |params|
        params.each do |_, value|
          value.rewind if value.is_a?(IO)
        end
      end
    end

    private def set_headers!(params) : HTTP::Headers
      params.each do |key, value|
        @headers.add(key, value)
      end

      @headers["User-Agent"] = @user_agent.to_s if @user_agent

      @headers
    end

    private def set_cookies!(cookies) : Nil
      cookies = @params_encoder.flatten_params(cookies)

      cookies.each do |k, v|
        @cookies << HTTP::Cookie.new(k.to_s, v.to_s)
      end
    end

    private def request_headers : HTTP::Headers
      headers = @headers.dup

      if cookie_header = headers["Cookie"]?
        return headers if cookie_header != @generated_cookie_header

        headers.delete("Cookie")
      end

      request_cookies = HTTP::Cookies.new

      @cookie_jar.try do |cookie_jar|
        cookie_jar.cookies_for(@url).to_h.each_value do |cookie|
          request_cookies << cookie
        end
      end

      @redirect_cookie_jar.cookies_for(@url).to_h.each_value do |cookie|
        request_cookies << cookie
      end

      @cookies.to_h.each_value do |cookie|
        request_cookies << cookie
      end

      request_cookies.add_request_headers(headers) unless request_cookies.empty?

      headers
    end

    private def add_request_cookie_header : Nil
      return if @headers.has_key?("Cookie")

      @cookies.add_request_headers(@headers)
      @generated_cookie_header = @headers["Cookie"]?
    end

    private def add_request_cookies_to_redirect_jar : Nil
      @cookies.each do |cookie|
        @redirect_cookie_jar.add(
          @url,
          HTTP::Cookie.new(
            cookie.name,
            cookie.value,
            path: cookie.path || "/",
            expires: cookie.expires,
            domain: cookie.domain,
            secure: cookie.secure,
            http_only: cookie.http_only,
            samesite: cookie.samesite,
            extension: cookie.extension,
            max_age: cookie.max_age,
            creation_time: cookie.creation_time
          )
        )
      end
    end

    protected def authenticate!
      return unless @user && @password

      if @auth == "basic"
        basic_auth!
      else
        digest_auth!
      end
    end

    private def basic_auth!
      auth = "Basic #{Base64.strict_encode("#{@user}:#{@password}")}"

      @headers["Authorization"] = auth
    end

    private def digest_auth!
      uri = URI.parse(@url)
      uri.user = @user
      uri.password = @password

      response = digest_auth_response(uri)

      www_authenticate = response.headers["WWW-Authenticate"]

      digest_auth = HTTP::Client::DigestAuth.new
      auth = digest_auth.auth_header(uri, www_authenticate, @method)

      @headers["Authorization"] = auth
    end

    private def digest_auth_response(uri)
      @http_client.exec(@method, uri.request_target)
    end

    private def set_proxy!(p_addr, p_port, p_user, p_pass)
      return unless p_addr && p_port

      @proxy = HTTP::Proxy::Client.new(p_addr, p_port, username: p_user, password: p_pass)
    end

    private def set_timeouts!
      @read_timeout.try { |timeout| @http_client.read_timeout = timeout }
      @write_timeout.try { |timeout| @http_client.write_timeout = timeout }
      @connect_timeout.try { |timeout| @http_client.connect_timeout = timeout }
    end

    # Extract the query parameters and append them to the `url`
    private def process_url_params(params : Hash | String) : String
      query_string = params.is_a?(String) ? params : @params_encoder.encode(params)

      if url.includes?("?")
        "&" + query_string
      else
        "?" + query_string
      end
    end
  end
end
