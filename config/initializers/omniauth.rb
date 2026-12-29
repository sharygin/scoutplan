# When a browser doesn't say where a request comes from (Sec-Fetch-Site; Safari before 16.4), Rails
# checks the form's token and reports having done so, with the controller's action. The checker
# omniauth-rails_csrf_protection 2.0.1 uses for the "Sign in with Google" button isn't a controller
# and has none, so it raised an error instead of going on to Google.
OmniAuth::RailsCsrfProtection::TokenVerifier.class_eval do
  private

  def action_name
    "omniauth"
  end
end
