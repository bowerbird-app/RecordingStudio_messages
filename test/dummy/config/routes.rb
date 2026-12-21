Rails.application.routes.draw do
  devise_for :users,
             skip: %i[sessions registrations passwords]

  recording_studio_user_auth_for :users

  # RecordingStudio engine is data/API-focused and has no browser root route.
  # Keep legacy links working by redirecting the base path to the app home.
  get "/recording_studio", to: redirect("/"), as: nil
  mount RecordingStudio::Engine, at: "/recording_studio"
  mount RecordingStudioRootSwitchable::Engine, at: "/recording_studio_root_switchable"
  mount RecordingStudioInternationalization::Engine, at: "/recording_studio_internationalization"
  mount RecordingStudioMessages::Engine, at: "/recording_studio_messages"
  mount RecordingStudioAccessible::Engine, at: "/recording_studio_accessible"
  mount RecordingStudioAccessible::Engine, at: "/admin/access", as: :recording_studio_admin_access
  mount RecordingStudioAttachable::Engine, at: "/recording_studio_attachable"
  mount RecordingStudioApi::Engine, at: "/recording_studio_api"
  mount RecordingStudioSiteSettings::Engine, at: "/recording_studio_site_settings"
  mount RecordingStudioTermsAndConditions::Engine, at: "/recording_studio_terms_and_conditions"
  mount RecordingStudioPublishable::Engine, at: "/", as: :recording_studio_publishable
  recording_studio_admin_for :admin, at: "/admin", root_section: :site_settings

  namespace :staff do
    resource :message_center, only: :show
  end
  namespace :dummy do
    get "page_picker", to: "page_picker#show", as: :page_picker
    get "inbox_cards", to: "inbox_cards#show", as: :inbox_cards
    get "inbox_widget", to: "inbox_cards#widget", as: :inbox_widget
    get "messages_overview", to: "inbox_cards#overview", as: :messages_overview
    get "messages_overview_empty", to: "inbox_cards#overview_empty", as: :messages_overview_empty
    get "empty_message_centers", to: "empty_message_centers#show", as: :empty_message_centers
    get "host_picker_nav", to: "host_picker_nav#show", as: :host_picker_nav
    get "picker_modal", to: "picker_modal#show", as: :picker_modal
    get "picker_modal_twice", to: "picker_modal#twice", as: :picker_modal_twice
    get "picker_modal_with_picker", to: "picker_modal#with_picker", as: :picker_modal_with_picker
    get "picker_then_modal", to: "picker_modal#picker_then_modal", as: :picker_then_modal
    get "picker_modal_with_nav", to: "picker_modal#with_nav", as: :picker_modal_with_nav
    get "nav_then_modal", to: "picker_modal#nav_then_modal", as: :nav_then_modal
  end
  get "/inbox", to: "customer/inboxes#show", as: :inbox

  get "up" => "rails/health#show", as: :rails_health_check

  root "home#index"

  mount RecordingStudioUser::Engine => RecordingStudioUser.config.mount_path, as: :recording_studio_users
end
