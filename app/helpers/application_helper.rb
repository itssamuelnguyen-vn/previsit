module ApplicationHelper
  # Same page in another locale (ADR-0004). After a POST (for example a form shown again
  # with errors) there is no GET page with the same path, so the link goes to the home page.
  def locale_switch_path(locale)
    if request.get? || request.head?
      url_for(request.path_parameters.merge(locale: locale, only_path: true))
    else
      root_path(locale: locale)
    end
  end

  # The clinic's phone as a tel: link, so a phone can call it with one tap (BR-030's advice, the footer).
  def clinic_phone_link
    link_to ClinicContact::PHONE, ClinicContact::PHONE_URI, class: "whitespace-nowrap"
  end
end
