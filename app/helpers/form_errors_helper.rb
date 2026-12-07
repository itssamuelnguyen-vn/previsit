# Links a field to its hint or its error for screen readers (docs/design/README.md, rule 3).
# When the field has an error, the error replaces the hint: it is a full sentence that already
# states the rule ("Password is too short (minimum is 8 characters)").
#   = form.password_field :password, class: "input", **field_error_attributes(@user, :password, hint_id: "user_password_hint")
#   - if @user.errors[:password].empty?
#     p#user_password_hint.hint = ...
#   = field_error(@user, :password)
module FormErrorsHelper
  def field_error_attributes(record, attribute, hint_id: nil)
    if record.errors[attribute].any?
      { aria: { invalid: true, describedby: field_error_id(record, attribute) } }
    elsif hint_id
      { aria: { describedby: hint_id } }
    else
      {}
    end
  end

  # One message per field: each one is already a full sentence (docs/design/README.md, voice),
  # so a second one ("Please enter your email." and "This email doesn't look right.") only adds noise.
  def field_error(record, attribute)
    return if record.errors[attribute].empty?

    tag.p(record.errors.full_messages_for(attribute).first, id: field_error_id(record, attribute), class: "field-error")
  end

  private

  def field_error_id(record, attribute)
    "#{record.model_name.param_key}_#{attribute}_error"
  end
end
