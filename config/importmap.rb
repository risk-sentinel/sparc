# Pin npm packages by running ./bin/importmap

# Every module is SPARC's own asset (sparc-1iq): nothing loads from a CDN. A
# same-origin pin needs no integrity hash in the browser; the vendored files'
# bytes are checked before they ship instead (lib/data/vendor/provenance.json,
# spec/lib/vendored_libraries_spec.rb). NIST SI-7 (software integrity), SR-11.
enable_integrity!

pin "application", integrity: false
pin "@hotwired/turbo-rails", to: "turbo.min.js", integrity: false
pin "@hotwired/stimulus", to: "stimulus.min.js", integrity: false
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js", integrity: false
pin_all_from "app/javascript/controllers", under: "controllers", integrity: false

# Cropper.js 1.6.2 for avatar crop/scale/center (#234): npm's dist/cropper.esm.js,
# vendored as vendor/javascript/cropperjs.js.
pin "cropperjs", integrity: false
