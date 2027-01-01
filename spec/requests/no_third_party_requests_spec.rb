# frozen_string_literal: true

require "rails_helper"

# sparc-1iq (ADR-0001, on the card): SPARC's pages make no automatic
# third-party requests. Every script, stylesheet, font and image a page loads
# on its own comes from SPARC itself; a link the user chooses to follow is not
# an automatic request. Read from each kind of page as rendered: the sign-in
# layout, the signed-in layout, the two pages that draw diagrams, the help
# drawer and the static error pages. Each stylesheet the page links is fetched
# too, because a font or image a stylesheet pulls in is a request the page
# makes on its own. NIST 800-53 SC-7 (boundary protection), SR-11.
RSpec.describe "No third-party requests (sparc-1iq)", type: :request do
  # The link relations a browser fetches without being asked. A canonical or
  # alternate link is only a pointer and is not fetched.
  # preconnect and dns-prefetch fetch nothing, but they open a connection to the
  # origin they name, which is a request to a third party all the same.
  def fetched_rels = %w[stylesheet modulepreload preload prefetch icon apple-touch-icon manifest preconnect dns-prefetch]

  def page
    Nokogiri::HTML(response.body)
  end

  # Every URL the page's own markup makes the browser fetch.
  def fetched_urls(doc)
    urls = doc.css("script[src]").map { _1["src"] }
    urls += doc.css("link[href]").select { (_1["rel"].to_s.split & fetched_rels).any? }.map { _1["href"] }
    urls += doc.css("img[src], source[src], iframe[src], embed[src], video[src], audio[src], input[type=image][src], track[src]").map { _1["src"] }
    urls += doc.xpath("//*[local-name()='image' or local-name()='use' or local-name()='feImage']").flat_map { [ _1["href"], _1["xlink:href"] ] }
    urls += doc.css("video[poster]").map { _1["poster"] }
    urls += doc.css("object[data]").map { _1["data"] }
    urls += doc.css("img[srcset], source[srcset]").flat_map { _1["srcset"].split(",").map { |c| c.strip.split(/\s+/).first } }
    importmap = doc.at_css("script[type='importmap']")
    urls += JSON.parse(importmap.text).fetch("imports").values if importmap
    urls += doc.css("style").flat_map { css_urls(_1.text) }
    urls.compact
  end

  def css_urls(css)
    css.scan(/url\(\s*["']?([^"')]+)["']?\s*\)/).flatten + css.scan(/@import\s+["']([^"']+)["']/).flatten
  end

  # Relative, data: or this host. Anything else is a third party.
  def third_party?(url)
    return false if url.start_with?("data:", "#")

    uri = URI.parse(url)
    uri.host.present? && uri.host != request.host
  rescue URI::InvalidURIError
    true
  end

  def own_stylesheets(doc)
    doc.css("link[href]").select { _1["rel"].to_s.split.include?("stylesheet") }.map { _1["href"] }.reject { third_party?(_1) }
  end

  # The URLs the page fetches, plus those its own stylesheets fetch.
  def all_fetched_urls
    doc = page
    urls = fetched_urls(doc)
    own_stylesheets(doc).each do |href|
      uri = URI.parse(href)
      get [ uri.path, uri.query ].compact.join("?")
      expect(response).to have_http_status(:ok), "#{href} did not load"
      urls += css_urls(response.body)
    end
    urls
  end

  shared_examples "loads nothing from a third party" do
    it "fetches every script, stylesheet, font and image from SPARC itself" do
      expect(response).to have_http_status(:ok)
      urls = all_fetched_urls
      expect(urls).not_to be_empty, "the page loads nothing, so this check would prove nothing"
      expect(urls.select { third_party?(_1) }.uniq).to eq([])
    end
  end

  context "on the sign-in page" do
    before { get "/login" }

    include_examples "loads nothing from a third party"
  end

  context "signed in" do
    # wiki/User-Guide-Administration.md carries a diagram.
    let(:slug) { "administration" }

    before { sign_in_as(create(:user, :admin)) }

    context "on the dashboard" do
      before { get "/" }

      include_examples "loads nothing from a third party"
    end

    # sparc-1iq (owner, 2026-12-31): an avatar is served through SPARC's storage
    # proxy. The redirect route would send the browser to the storage service,
    # which on S3 is the bucket's own origin.
    context "with an avatar" do
      let(:avatar) { Rails.root.join("app/assets/images/sparc_admin.jpg") }

      before do
        user = create(:user)
        user.avatar.attach(io: File.open(avatar), filename: "avatar.jpg", content_type: "image/jpeg")
        sign_in_as(user)
        get "/"
      end

      it "shows it from SPARC itself, answering with the image rather than a redirect" do
        srcs = page.css("img").map { _1["src"] }.grep(%r{/rails/active_storage/})
        expect(srcs).not_to be_empty, "the page shows no avatar, so this check would prove nothing"
        expect(srcs).to all(start_with("/rails/active_storage/blobs/proxy/"))

        get srcs.first
        expect(response).to have_http_status(:ok)
        expect(response.media_type).to eq("image/jpeg")
        expect(response.body.b).to eq(File.binread(avatar))
      end
    end

    context "on a list page" do
      before { get ssp_documents_path }

      include_examples "loads nothing from a third party"
    end

    context "on the OSCAL overview" do
      before { get oscal_overview_path }

      include_examples "loads nothing from a third party"
    end

    context "on the help index" do
      before { get help_path }

      include_examples "loads nothing from a third party"
    end

    context "on a help guide with a diagram" do
      before { get help_guide_path(slug) }

      include_examples "loads nothing from a third party"
    end

    # Every guide, not one: a guide's Markdown may carry an image of its own,
    # and the sanitiser lets an https: src through.
    it "loads nothing from a third party in any guide's body" do
      slugs = UserGuideLibrary.all.map(&:slug)
      expect(slugs.size).to eq(16)
      offenders = slugs.flat_map do |s|
        get help_guide_path(s)
        expect(response).to have_http_status(:ok)
        fetched_urls(page).select { third_party?(_1) }.map { "#{s}: #{_1}" }
      end
      expect(offenders).to eq([])
    end

    context "in the help drawer" do
      before { get help_guide_path(slug), params: { drawer: "1" } }

      it "fetches every image from SPARC itself" do
        expect(response).to have_http_status(:ok)
        expect(fetched_urls(page).select { third_party?(_1) }.uniq).to eq([])
      end
    end
  end

  context "on the static error pages" do
    %w[400 404 406-unsupported-browser 422 500].each do |name|
      context "public/#{name}.html" do
        before { get "/#{name}.html" }

        it "fetches nothing from a third party" do
          expect(response).to have_http_status(:ok)
          expect(fetched_urls(page).select { third_party?(_1) }.uniq).to eq([])
        end
      end
    end
  end
end
