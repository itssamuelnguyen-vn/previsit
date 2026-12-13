# BR-065 (M12): the patient's Account page. Shows the email (read-only) and changes the display name, nothing else.
# A doctor gets a 404 (AccountPolicy::Scope); a signed-out visitor goes to sign in and comes back (Authentication).
class AccountsController < ApplicationController
  before_action :set_account

  def show
    authorize @account, policy_class: AccountPolicy
  end

  # A shared demo patient is refused by AccountPolicy#update? (the page shows no Save button for them, so only a
  # request sent by hand gets here), and ApplicationController sends them home with "not allowed".
  def update
    authorize @account, policy_class: AccountPolicy

    if @account.update(account_params)
      redirect_to account_path, notice: t(".saved"), status: :see_other
    else
      render :show, status: :unprocessable_content
    end
  end

  private

  # A separate object from Current.user, so a refused name is shown in the form but never in the header.
  def set_account
    @account = policy_scope(User, policy_scope_class: AccountPolicy::Scope).find(Current.user.id)
  end

  # Only the display name: never the email, the role or the password (BR-002).
  def account_params
    params.expect(user: [ :display_name ])
  end
end
