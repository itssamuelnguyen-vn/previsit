# Links a field to its hint and its error for screen readers (docs/design/README.md, rule 3):
#   = form.password_field :password, class: "input", **field_error_attributes(@user, :password, hint_id: "user_password_hint")
#   p#user_password_hint.hint = ...
#   = field_error(@user, :password)
module FormErrorsHelper
  def field_error_attributes(record, attribute, hint_id: nil)
    error = record.errors[attribute].any?
    described_by = [ hint_id, (field_error_id(record, attribute) if error) ].compact
    return {} if described_by.empty?

    { aria: { invalid: (true if error), describedby: described_by.join(" ") }.compact }
  end

  def field_error(record, attribute)
    return if record.errors[attribute].empty?

    tag.p(record.errors.messages_for(attribute).to_sentence, id: field_error_id(record, attribute), class: "field-error")
  end

  private

  def field_error_id(record, attribute)
    "#{record.model_name.param_key}_#{attribute}_error"
  end
end
