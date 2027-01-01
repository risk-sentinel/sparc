# #1416 — a conditional GET whose response carries a STRONG ETag.
#
# A proxy that compresses a response weakens its ETag to W/"…" (nginx does), and
# the client sends that form back. RFC 9110 §13.1.2 has If-None-Match compared
# weakly, so W/"x" matches "x"; Rails 8.1 compares the text, finds no match and
# sends the whole body again.
#
# Call it only where the response's own ETag is strong, just before the
# comparison. Every other response gets a weak tag from Rack::ETag, which
# Rack::ConditionalGet compares with this same header as text: dropping the W/
# for those would lose the 304 they answer today.
module WeakIfNoneMatch
  private

  def compare_if_none_match_weakly
    return unless request.if_none_match

    validators = request.if_none_match_etags.map { |etag| etag.delete_prefix("W/") }
    request.set_header(ActionDispatch::Http::Cache::Request::HTTP_IF_NONE_MATCH, validators.join(", "))
  end
end
