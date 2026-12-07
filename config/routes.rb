Rails.application.routes.draw do
  if Rails.env.development?
    require "sidekiq/web"
    mount Sidekiq::Web => "/sidekiq"
  end

  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.slim)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  # BR-071, ADR-0004: every page lives under /en or /vi. A URL without a locale is
  # redirected by the Localization concern; an unknown locale (/xx/...) matches no route (404).
  scope "(:locale)", locale: /en|vi/ do
    resource :session
    resource :registration, only: %i[new create]
    resources :passwords, param: :token

    root "home#index"
  end
end
