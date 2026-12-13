# frozen_string_literal: true

# Formatting for the event page's weather box
module WeatherHelper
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
