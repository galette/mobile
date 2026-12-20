# Galette mobile website

This branch holds the website to be published at
<https://galette.github.io/mobile/>.

It uses the [Galette theme](https://github.com/galette/theme-ghpages), made for
the plugins, with its presentation layout. The text is in `index.md` and
`fr/index.md`, the screens of each language in `images/en` and `images/fr`.

What the theme does not plan for an application is overridden here:

| File | Instead of |
| --- | --- |
| `_includes/download-urls.html` | the download button: there is no release yet. Remove it once there is one |
| `_includes/maintainer.html` | the “Maintained by the Galette team” label, with “In preparation” |
| `_includes/footer.html` | the mentions of a plugin, and the link to its license |
| `_includes/landing.html` | the links of the bar, and the body of the roadmap page |
| `assets/css/landing.scss` | the laptop of the header, with phones |

Their strings are in `_data/mobile.yml`.

The roadmap page shows the cards of the
[Galette roadmap](https://github.com/orgs/galette/projects/5) that are about the
application. `bin/roadmap.py` writes them to `_data/roadmap.json`: run it and
commit the result after changing a card, then translate any new text in
`_data/mobile.yml`.

The screens are those of the application, drawn by a widget test with a made-up
member.
