module FlashHelper
  # Renders the flash partial once per page. A form page calls it inside its column, so the flash lines up with
  # the form; the layout calls it too, which then does nothing (the view is rendered before the layout).
  def render_flash_once
    return if @flash_rendered

    @flash_rendered = true
    render "layouts/flash"
  end
end
