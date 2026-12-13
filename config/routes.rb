Rails.application.routes.draw do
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
    resource :registration, only: %i[new create] do
      get :check_email
    end
    resources :passwords, param: :token
    resources :confirmations, only: %i[ show update ], param: :token
    # The doctor's appointment page (BR-004, BR-005): the patient, the intake form and the AI summary, and Retry
    # (BR-052). Under /schedule: the doctor's area. Its own controller; the patient's AppointmentsController is apart.
    scope "schedule", as: "schedule" do
      resources :appointments, only: %i[ show ], controller: "doctor_appointments" do
        post :summary_retry, on: :member
      end
    end
    # The doctor's Schedule page (BR-010 to BR-013): GET a week, POST one slot, DELETE (soft delete) one slot.
    resources :availability_slots, path: "schedule", only: %i[ index create destroy ]
    # The patient's booking page (BR-020 to BR-023): GET /book chooses doctor, day and time; POST books one slot.
    get "book", to: "appointments#new", as: :book
    # "My appointments" and cancel (BR-024, BR-030): PATCH, not DELETE, because a cancelled appointment stays.
    resources :appointments, only: %i[ index create ] do
      patch :cancel, on: :member
      # The patient's intake form (BR-040 to BR-045): one per appointment, sent once, then read only.
      resource :intake_form, only: %i[ new create show ]
    end

    # One-click demo sign in, only while config.x.demo_login is on. The constraint is checked on every request, so
    # with the flag off this route does not exist at all: a POST is a 404. Two fixed roles, never an email.
    constraints(->(_request) { Rails.configuration.x.demo_login }) do
      post "demo_login/:role", to: "demo_sessions#create", as: :demo_login, constraints: { role: /patient|doctor/ }
    end

    # The patient's Account page (M12, BR-065): GET shows it, PATCH changes the display name. Patients only.
    resource :account, only: %i[ show update ]

    # The short privacy page (M9): public, linked from the footer of every page.
    get "privacy", to: "privacy#show", as: :privacy

    root "home#index"
  end
end
