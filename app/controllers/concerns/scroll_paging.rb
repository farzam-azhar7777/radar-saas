# Long lists load one ScrollPage at a time. The first page renders inside the
# full view; later pages are frame requests and get only their rows back.
module ScrollPaging
  private

  def scroll_page(scope, **options)
    page = ScrollPage.of(scope, page: params[:page], **options)
    render partial: "shared/scroll_page", locals: { page: } if turbo_frame_request?
    page
  end
end
