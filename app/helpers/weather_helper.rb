# frozen_string_literal: true

# Formatting for the event page's weather box
module WeatherHelper
  # The icon class for a WeatherService::Summary. The Font Awesome kit may be the free tier, so
  # the free icon is the default; set FONT_AWESOME_PRO=true for a Pro kit's more specific icons
  # (drizzle, sleet, hail and the like).
  def weather_icon(summary)
    pro = ActiveModel::Type::Boolean.new.cast(ENV.fetch("FONT_AWESOME_PRO", nil))
    (pro && summary.pro_icon) || summary.icon
  end

  # "6am", "3pm"
  def weather_time(time)
    time&.strftime("%-l%P")
  end

  def weather_degrees(value)
    "#{value.round}°"
  end

  # Inches of rain (or melted snow): "0″", "0.25″", "1.5″"
  def weather_precipitation(inches)
    return "0″" if inches.to_f < 0.01

    "#{number_with_precision(inches, precision: 2, strip_insignificant_zeros: true)}″"
  end
end
