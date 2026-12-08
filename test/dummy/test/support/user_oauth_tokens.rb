# frozen_string_literal: true

# A user OAuth token, the same shape Recording Studio API accepts from MCP.
# client_credentials tokens stay on IssueOauthAccessToken. This registers one
# authenticator for a person on a real access recording.
module UserOauthTokens
  def issue_user_oauth_token(person:, access_recording:, api_client:)
    token = "rsoauth_at_#{SecureRandom.urlsafe_base64(32)}"
    credential = UserOauthCredential.new(
      api_client: api_client,
      access_recording: access_recording,
      person: person
    )
    authenticator = UserOauthAuthenticator.new(token, credential)
    RecordingStudioApi.register_token_authenticator(authenticator)
    user_oauth_authenticators << authenticator
    token
  end

  def clear_user_oauth_tokens!
    list = RecordingStudioApi.configuration.token_authenticators
    user_oauth_authenticators.each { |authenticator| list.delete(authenticator) }
    user_oauth_authenticators.clear
  end

  def user_oauth_authenticators
    @user_oauth_authenticators ||= []
  end

  class UserOauthCredential
    def initialize(api_client:, access_recording:, person:)
      @api_client = api_client
      @access_recording = access_recording
      @person = person
    end

    attr_reader :api_client

    def oauth_authorization
      @authorization ||= Struct.new(:manager_actor).new(@person)
    end

    def effective_access_recording
      @access_recording
    end

    def effective_access_recording_id
      @access_recording.id
    end

    def active_for_authentication?
      true
    end

    def last_used_at
      nil
    end

    def update_column(*)
      nil
    end

    def revoke_tokens_on_expiry!(*); end
  end

  class UserOauthAuthenticator
    def initialize(token, credential)
      @token = token
      @credential = credential
    end

    def valid_format?(candidate)
      candidate == @token
    end

    def call(token:)
      { credential: @credential } if token == @token
    end
  end
end
