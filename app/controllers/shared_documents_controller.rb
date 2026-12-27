# frozen_string_literal: true

# Opens a library document's file. Its link can be passed on: whoever has it needs no account, whatever
# the document's visibility or expiration, for as long as the document exists.
class SharedDocumentsController < ApplicationController
  include ActiveStorage::SetCurrent

  skip_before_action :authenticate_user!

  # PDFs and pictures open in the browser and anything else downloads, whatever is asked for here: see
  # Active Storage's content_types_allowed_inline. The address this leads to stops working after a few
  # minutes, so it's the link to here that's worth keeping.
  def show
    document = Document.find_by(documentable_type: "Unit", share_token: params[:token])
    return head :not_found unless document&.file&.attached?

    response.headers["X-Robots-Tag"] = "noindex"
    redirect_to document.file.url(disposition: :inline, filename: document.download_name), allow_other_host: true
  end
end
