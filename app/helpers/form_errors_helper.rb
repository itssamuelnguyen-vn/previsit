# Links a field to its error for screen readers (docs/design/README.md, rule 3):
#   = form.password_field :password, class: "input", **field_error_attributes(@user, :password)
#   = field_error(@user, :password)
module FormErrorsHelper
  def field_error_attributes(record, attribute)
    return {} if record.errors[attribute].empty?

    { aria: { invalid: true, describedby: field_error_id(record, attribute) } }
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
