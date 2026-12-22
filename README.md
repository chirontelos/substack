# Substack to PDF

Download the posts, notes and restacks of a Substack author, store a clean offline copy of each entry as HTML, and render them as PDFs.

The tool was originally written for a single Substack publication, but the publication or profile URL can be changed with `--publication` (or its alias `--author`) or a configuration file.

## Features

- Reads the public Substack archive API and paginates through every post.
- Reads the author's profile activity feed, including accounts that only have notes and no publication posts.
- Saves notes as HTML/PDF with their text, images and referenced-post cards.
- Saves restacked posts and notes as link-only entries instead of copying the original content.
- Detects entries that have not been downloaded yet (`--check-new`).
- Checks every profile or publication already downloaded under `--root` when `--check-new` is used without `--publication`.
- Saves article HTML with remote images embedded as data URIs, so the files work offline.
- Keeps each publication in its own author folder, with separate HTML and PDF directories.
- Renders individual PDFs, or one combined PDF containing every saved post.
- Stores all combined PDFs in a shared `single-pdfs/` folder, named after the author by default.
- Skips files that already exist unless `--force` is used.
- Reads defaults from a YAML file with `--config`.
- Keeps a log of failures in `<root>/<author>/errors.log`.

## Requirements

- Ruby 3.1 or newer.
- Bundler.
- Google Chrome or Chromium, required by Ferrum.
- A graphical session (or Xvfb) because the scraper launches a visible Chromium window.

Install the dependencies:

```bash
bundle install
```

## Quick start

A publication is required unless a configuration file or a full `--post` URL provides it. The exception is `--check-new`: without `--publication`, it scans every profile or publication that has already been downloaded at least once under `--root`.

```bash
# Download every post and generate both HTML and PDF files
bundle exec ruby substack_to_pdf.rb --publication https://codingchallenges.substack.com

# Show the posts available in the archive
bundle exec ruby substack_to_pdf.rb --publication https://codingchallenges.substack.com --list

# Show only the posts that have not been downloaded yet
bundle exec ruby substack_to_pdf.rb --publication https://codingchallenges.substack.com --check-new

# Check every profile or publication already downloaded under ./output
bundle exec ruby substack_to_pdf.rb --check-new

# Download only the first 5 posts that are not saved yet
bundle exec ruby substack_to_pdf.rb --publication https://codingchallenges.substack.com --limit 5
```

Or save the publication once in a config file:

```bash
cp substack_to_pdf.example.yml substack_to_pdf.yml
# edit substack_to_pdf.yml
bundle exec ruby substack_to_pdf.rb --config substack_to_pdf.yml
```

By default everything is written under the `output/` directory next to the script, grouped by author. For example, `codingchallenges.substack.com` goes to `output/codingchallenges/`, while `https://substack.com/@nntaleb` goes to `output/nntaleb/` and `https://substack.com/@3blue1brown` goes to `output/3blue1brown/`.

## Docker

The image includes Ruby, Chromium, Xvfb, and the Liberation/DejaVu fonts. Chromium runs under Xvfb automatically, so no graphical session is needed on the host.

Build the image and run commands with the local `output/` directory mounted:

```bash
mkdir -p output
docker build -t substack-to-pdf .

# Show the posts available in the archive
docker run --rm -v "$PWD/output:/app/output" substack-to-pdf \
  --publication https://codingchallenges.substack.com --list

# Download a profile's posts, notes, and restacks
docker run --rm -v "$PWD/output:/app/output" substack-to-pdf \
  --publication https://substack.com/@nntaleb

# Check every profile or publication already downloaded under ./output
docker run --rm -v "$PWD/output:/app/output" substack-to-pdf --check-new
```

To use a configuration file, mount it into the container:

```bash
docker run --rm \
  -v "$PWD/output:/app/output" \
  -v "$PWD/substack_to_pdf.yml:/app/substack_to_pdf.yml:ro" \
  substack-to-pdf --config substack_to_pdf.yml
```

Docker Compose is also configured:

```bash
docker compose build

# Run the scraper with any CLI flags
docker compose run --rm substack --publication https://codingchallenges.substack.com --list
docker compose run --rm substack --check-new

# Debug or run tests inside the image
docker compose run --rm -it substack bash
docker compose run --rm substack bundle exec ruby test/substack_to_pdf_test.rb
```

Running the image with no arguments prints `--help`. Flags such as `--list` or `--publication` are shorthand for `bundle exec ruby substack_to_pdf.rb ...`; explicit commands such as `bundle`, `ruby`, or `bash` are passed through unchanged.

On startup the container checks the owner of the mounted `/app/output` folder and runs the scraper as that UID/GID, so files written there belong to the host user. If the folder is root-owned (for example, when Docker auto-creates a missing bind-mount directory), the entrypoint fixes its ownership before dropping privileges. You can override the runtime user explicitly with `PUID` and `PGID`:

```bash
docker run --rm \
  -e PUID="$(id -u)" -e PGID="$(id -g)" \
  -v "$PWD/output:/app/output" \
  substack-to-pdf --check-new

# With Docker Compose:
PUID="$(id -u)" PGID="$(id -g)" docker compose run --rm substack --check-new
```

The image's fallback UID/GID is `1000`, and can also be changed at build time:

```bash
docker build --build-arg UID="$(id -u)" --build-arg GID="$(id -g)" -t substack-to-pdf .
# or, with Docker Compose:
UID="$(id -u)" GID="$(id -g)" docker compose build
```

## Posts, notes and restacks

For Substack-hosted authors, the tool combines the publication archive with the author's profile activity feed. This means profiles such as `https://substack.com/@nntaleb` and `https://substack.com/@3blue1brown` still work, even when an account has no normal publication posts: their notes are downloaded as individual HTML/PDF files.

```bash
bundle exec ruby substack_to_pdf.rb --publication https://substack.com/@nntaleb
bundle exec ruby substack_to_pdf.rb --post https://substack.com/@3blue1brown/note/c-123456789
```

Notes include their text, images, and any referenced post as a clickable card. Restacked posts and notes are saved as a short entry that links to the original, instead of copying the whole original into the PDF.

Activities are merged chronologically with regular posts, so `--limit` applies to the newest entries across both sources. Only Substack-hosted authors (`*.substack.com`) have a readable profile feed; custom-domain publications continue to use their publication archive.

## How "new posts" are detected

A post is considered new when its generated HTML file does not exist in the author's HTML directory, for example `output/codingchallenges/html/`. Every successful export always writes an HTML file, even when PDF generation is enabled, so the HTML library is used as the record of what has already been downloaded.

`--check-new` only reports the missing posts and exits; it does not download them. Run the exporter normally afterwards and the existing posts will be skipped automatically:

```bash
bundle exec ruby substack_to_pdf.rb --publication https://codingchallenges.substack.com --check-new
bundle exec ruby substack_to_pdf.rb --publication https://codingchallenges.substack.com
```

When `--publication` is omitted, `--check-new` checks every profile or publication that has already been downloaded at least once under `--root` (the default `output/`). A folder counts as previously downloaded when it contains an `html/` directory, so a single command can report new entries for every author you have exported before. The aliases `--all-authors` and `--all-publications` make that behavior explicit:

```bash
# only this publication
bundle exec ruby substack_to_pdf.rb --publication https://codingchallenges.substack.com --check-new

# every profile/publication already downloaded under ./output,
# such as codingchallenges, nntaleb and 3blue1brown
bundle exec ruby substack_to_pdf.rb --check-new
bundle exec ruby substack_to_pdf.rb --check-new --all-authors
bundle exec ruby substack_to_pdf.rb --check-new --all-publications
```

Author folders are recognized by their `html/` directory. The folder name is converted back to a publication URL: a publication folder such as `codingchallenges` becomes `https://codingchallenges.substack.com`, a profile folder such as `nntaleb` becomes `https://nntaleb.substack.com`, and a custom-domain folder such as `letters.example.com` is used as-is. A full post URL passed with `--post` still limits the check to that post's publication. With `--json`, each entry also includes an `author` field.

`--all-authors` and `--all-publications` cannot be combined with `--publication`, `--author`, or a full post URL in `--post`.

`--limit` and `--post` also apply to `--check-new`. For export and `--check-new`, `--limit` counts only posts that are not saved yet. A warning is printed so the behavior is explicit. When `--check-new` scans all authors, `--limit` applies to each author separately, so every publication is still reported.

Archive pages are read lazily. With `--limit`, export, `--list`, and `--check-new` stop fetching archive pages as soon as enough matching posts have been found. If some posts are already saved, fetching continues until the requested number of unsaved posts is reached.

## Configuration file

`--config FILE` reads defaults from a YAML file. Command-line flags always win over config values.

```yaml
publication: https://codingchallenges.substack.com
root: ./output
limit: 5
post:
  - my-post-slug
first:
  - welcome
order: asc
force: false
html_only: false
quiet: false
json: false
```

Supported keys:

| Key | Type | Equivalent option |
| --- | --- | --- |
| `publication` | string | `--publication` / `--author` |
| `root` | string | `--root` |
| `limit` | integer | `--limit` |
| `post` | string or list | `--post` |
| `first` | string or list | `--first` |
| `order` | `asc` or `desc` | `--order` |
| `force` | boolean | `--force` |
| `html_only` | boolean | `--html-only` |
| `quiet` | boolean | `--quiet` |
| `json` | boolean | `--json` |

Modes such as `--list`, `--check-new`, `--pdf-only`, and `--single-pdf` are intentionally not part of the config file. Choose them on the command line. Unknown keys produce a warning.

See `substack_to_pdf.example.yml` for a commented template.

## Options

| Option | Description |
| --- | --- |
| `--config FILE` | Load defaults from a YAML configuration file. CLI flags override config values. |
| `--root DIR` | Root directory for generated files. Default: `./output`. Each author gets a subfolder inside it. |
| `--publication URL` | Author/publication to scrape. Accepts a bare handle (`nntaleb`), `@nntaleb`, the homepage, the `/archive` URL, a Substack profile URL such as `https://substack.com/@3blue1brown`, or a custom domain, with or without `https://`. Only the scheme, host and port are used, so `/archive`, `/posts` and query strings such as `utm_*` are dropped. A full `/p/` post URL or `/note/` URL is rejected; pass it with `--post` instead. Required unless set by `--config`, inferred from a full `--post` URL, or omitted with `--check-new` to scan every already-downloaded profile or publication. |
| `--author URL` | Alias for `--publication`. |
| `--post SLUG_OR_URL` | Process only the matching post or note. Repeat the option or separate values with commas to select several entries. Accepts post URLs, note URLs such as `https://substack.com/@3blue1brown/note/c-123`, and note IDs such as `c-123`. If you pass a full post or note URL and omit `--publication`/`--author`, the author is inferred from that URL. |
| `--limit N` | Process at most N posts. For export and `--check-new`, only posts that are not saved yet are counted. |
| `--list` | List the archive posts and exit. |
| `--check-new` | List posts, notes, and restacks that have no saved HTML yet and exit. Without `--publication`, checks every profile or publication already downloaded under `--root`, recognized by an existing `html/` folder. |
| `--all-authors` | With `--check-new`, explicitly check every profile or publication folder under `--root`. Cannot be combined with `--publication`, `--author`, or a full `--post` URL. |
| `--all-publications` | Alias for `--all-authors`. |
| `--pdf-only` | Convert HTML files already present in the author's `html/` folder to PDFs, without scraping the archive. |
| `--single-pdf` | Combine the author's saved HTML files into one PDF. Default: `output/single-pdfs/<author>-all-posts.pdf`. |
| `--name NAME` | With `--single-pdf`, write to `<root>/single-pdfs/NAME.pdf`. A custom name is not overwritten unless `--force` is used. |
| `--path PATH` | With `--single-pdf`, write the combined PDF to exactly this path. A custom path is not overwritten unless `--force` is used. |
| `--first SLUG_OR_FILE` | With `--single-pdf`, place the given saved post first. Repeat the option or separate values with commas to select several posts. |
| `--order ORDER` | With `--single-pdf`, sort the remaining numbered posts in `asc` or `desc` order. Default: `asc`. |
| `--force` | Overwrite existing HTML/PDF files, including custom single PDFs. |
| `--html-only` | Save only the scraped HTML; do not generate PDFs. |
| `--dry-run` | Print what would be downloaded, converted, or written without writing files or launching the browser. |
| `--allow-empty` | Exit with status 0 when no posts or files are selected. Without it, an empty result exits with status 2. |
| `--quiet` | Suppress progress messages. Data and warnings are still printed. |
| `--json` | Emit JSON instead of text for `--list` and `--check-new`. |
| `--version` | Show the program version. |
| `-h`, `--help` | Show the command help. |

Only one mode can be selected at a time: `--list`, `--check-new`, `--pdf-only`, or `--single-pdf`. Combining modes is an error rather than silently choosing one.

Flags that do not apply to the selected mode produce a warning and are ignored. For example, `--first` is only used by `--single-pdf`, and `--json` is only used by `--list` and `--check-new`.

`--pdf-only` and `--single-pdf` use `--publication` (or its alias `--author`) to find that author's HTML folder. Pass the same publication URL that was used to download the posts, or a post URL with `--post`, which also identifies the publication.

### Selecting posts

`--post` accepts any of these forms:

```bash
--post my-post-slug
--post https://codingchallenges.substack.com/p/my-post-slug
--post my-post-slug,another-post
--post my-post-slug --post another-post
```

A bare slug needs the publication separately:

```bash
bundle exec ruby substack_to_pdf.rb \
  --publication https://codingchallenges.substack.com \
  --post my-post-slug

# same thing using the alias and a bare handle
bundle exec ruby substack_to_pdf.rb \
  --author codingchallenges \
  --post my-post-slug
```

When `--post` contains a full post URL, it also selects the publication. This works without `--publication`, and the post is saved under that author's folder:

```bash
bundle exec ruby substack_to_pdf.rb \
  --post https://codingchallenges.substack.com/p/my-post-slug \
  --html-only
```

The same holds for `--pdf-only`, `--single-pdf`, `--check-new`, and `--list`. An explicit `--publication` or `--author` always wins. Passing post URLs from more than one publication in the same run is rejected.

Substack profile URLs, bare handles and `@handles` are converted to the publication subdomain automatically, so these are equivalent:

```bash
bundle exec ruby substack_to_pdf.rb --publication https://substack.com/@nntaleb
bundle exec ruby substack_to_pdf.rb --publication https://nntaleb.substack.com
bundle exec ruby substack_to_pdf.rb --publication nntaleb
bundle exec ruby substack_to_pdf.rb --publication @nntaleb
bundle exec ruby substack_to_pdf.rb --author nntaleb
```

A full `/p/` post URL or `/note/` URL must be passed with `--post`. Passing it to `--publication` or `--author` is an error instead of silently exporting the whole archive.

This also applies to `--post` URLs like `https://substack.com/@nntaleb/p/my-post-slug`. Query strings and extra path segments are dropped from regular publication URLs too, so `https://letters.example.com/?utm_source=newsletter` becomes `https://letters.example.com`.

`--first` accepts a slug, an HTML file name, or an absolute path to an HTML file:

```bash
--first my-post-slug
--first 2026-09-23-my-post-slug.html
--first /path/to/output/codingchallenges/html/2026-09-23-my-post-slug.html
```

### Exit codes

```text
0  success
1  usage or configuration error
2  the requested work produced nothing
```

Exit status 2 is used when `--list` or export selects no posts, or when `--pdf-only` / `--single-pdf` finds no HTML files. Use `--allow-empty` when an empty result is expected, for example in a cron job. `--check-new` treats “no new posts” as success.

### Dry runs, quiet mode, and JSON

Preview work without writing files or launching Chrome:

```bash
bundle exec ruby substack_to_pdf.rb \
  --post https://codingchallenges.substack.com/p/my-post-slug \
  --dry-run
```

Suppress progress messages:

```bash
bundle exec ruby substack_to_pdf.rb --publication https://codingchallenges.substack.com --limit 5 --quiet
```

Emit machine-readable output for listing commands:

```bash
bundle exec ruby substack_to_pdf.rb --publication https://codingchallenges.substack.com --list --json
bundle exec ruby substack_to_pdf.rb --publication https://codingchallenges.substack.com --check-new --json
```

The JSON output is an array of objects with `date`, `slug`, `title`, and `url`. Warnings still go to stderr, so stdout remains valid JSON.

## Examples

Download everything:

```bash
bundle exec ruby substack_to_pdf.rb --publication https://codingchallenges.substack.com
```

Save only the HTML for the latest three unsaved posts:

```bash
bundle exec ruby substack_to_pdf.rb --publication https://codingchallenges.substack.com --limit 3 --html-only
```

Download a single post and overwrite it if it already exists:

```bash
bundle exec ruby substack_to_pdf.rb --publication https://codingchallenges.substack.com --post my-post-slug --force
```

Use a different root directory:

```bash
bundle exec ruby substack_to_pdf.rb --publication https://codingchallenges.substack.com --root ~/Documents/substack
```

Generate PDFs from HTML files that were saved earlier:

```bash
bundle exec ruby substack_to_pdf.rb --publication https://codingchallenges.substack.com --pdf-only
```

Generate a single combined PDF, with the intro post first:

```bash
bundle exec ruby substack_to_pdf.rb --publication https://codingchallenges.substack.com --single-pdf --first welcome
```

The default output is `output/single-pdfs/<author>-all-posts.pdf`.

Generate a combined PDF with a custom name in the shared `single-pdfs/` folder:

```bash
bundle exec ruby substack_to_pdf.rb --publication https://codingchallenges.substack.com --single-pdf --name minha-colecao
```

That creates `output/single-pdfs/minha-colecao.pdf`. If that file already exists, the command refuses to overwrite it unless `--force` is passed.

Generate a combined PDF at an explicit path:

```bash
bundle exec ruby substack_to_pdf.rb --publication https://codingchallenges.substack.com --single-pdf --path ~/Documents/all-posts.pdf
```

Read another profile:

```bash
bundle exec ruby substack_to_pdf.rb \
  --publication https://substack.com/@3blue1brown \
  --root output-3blue1brown
```

The URL may be the publication homepage, its `/archive` page, a profile URL, or just the host:

```bash
bundle exec ruby substack_to_pdf.rb --publication codingchallenges.substack.com/archive
```

The scraper does not read the publication homepage. It reads the public archive API at `/api/v1/archive` and then each post's canonical URL. This means a customized homepage layout does not affect the result. Passing the `/archive` URL is still supported and is normalized to the publication origin.

When switching publications, you no longer need separate `--root` directories for isolation: each author automatically gets its own subfolder. You may still use `--root` to choose a different root directory.

## Output layout

```text
output/
├── 3blue1brown/
│   ├── assets/          # Cached images, keyed by the SHA-256 of their URL
│   ├── html/            # One clean, self-contained HTML file per post or note
│   ├── pdf/             # One PDF per post or note
│   ├── combined.html    # Last generated combined document for this author
│   └── errors.log       # Failures for this author
├── codingchallenges/
│   ├── assets/
│   ├── html/
│   ├── pdf/
│   ├── combined.html
│   └── errors.log
├── nntaleb/
│   ├── assets/
│   ├── html/
│   ├── pdf/
│   ├── combined.html
│   └── errors.log
└── single-pdfs/
    ├── 3blue1brown-all-posts.pdf
    ├── codingchallenges-all-posts.pdf
    ├── nntaleb-all-posts.pdf
    └── minha-colecao.pdf
```

The author folder name is derived from the publication host or profile handle: `codingchallenges.substack.com` becomes `codingchallenges`, `https://substack.com/@nntaleb` becomes `nntaleb`, and `https://substack.com/@3blue1brown` becomes `3blue1brown`. A custom domain uses the domain name with `www.` removed.

All combined PDFs go to the shared `output/single-pdfs/` folder, regardless of author. The default file name includes the author slug, so generating one for each publication does not overwrite the other.

### Upgrading from the old flat layout

Older versions stored files directly in `output/html`, `output/pdf`, `output/assets` and `output/errors.log`. These are not moved automatically. To keep an existing download, move them into the new author folder (this example uses `nntaleb`):

```bash
cd /home/ubuntu/substack
mkdir -p output/nntaleb
mv output/html output/nntaleb/html
mv output/pdf output/nntaleb/pdf
mv output/assets output/nntaleb/assets
mv output/errors.log output/nntaleb/errors.log 2>/dev/null || true
mv output/combined.html output/nntaleb/combined.html 2>/dev/null || true
```

If you previously used a flat directory such as `output-nntaleb`, move it the same way into `output/nntaleb/` or keep using `--root output-nntaleb`. Otherwise, the program will simply treat the posts as new and download them again.

Post files are named after the post or note title, for example `A-vida-é-um-sonho.html` and `A-vida-é-um-sonho.pdf`. Spaces are replaced with hyphens, characters that are not safe in filenames are replaced, titles are limited to 11 words, and duplicate titles get a post-id suffix such as `Title-123.html`. Older `YYYY-MM-DD-slug.html` files are still recognized as already saved.

## Testing

Run the test suite with:

```bash
bundle exec ruby test/substack_to_pdf_test.rb
```

## Architecture

The script is a thin entry point. The implementation lives under `lib/substack_to_pdf/` and follows a small clean-architecture layering:

```text
substack_to_pdf.rb                  Entry point
lib/substack_to_pdf.rb              Loads the application
lib/substack_to_pdf/cli.rb          Command-line parsing and dependency wiring
lib/substack_to_pdf/settings.rb     Validated configuration value object
lib/substack_to_pdf/domain/         Post entity and archive selection rules
lib/substack_to_pdf/use_cases/      Application workflows
lib/substack_to_pdf/infrastructure/ External adapters and file-system access
```

- **Domain** (`Domain::Post`, `Domain::PostSelector`) contains the post model and selection rules without I/O.
- **Use cases** describe what the application does: export posts, list posts, check for new posts, convert HTML to PDF, and combine HTML files into one PDF.
- **Infrastructure** contains adapters for Ferrum, the Substack archive API, HTTP image caching, Nokogiri HTML processing, PDF rendering, and the output file system.
- **CLI** parses options, builds the concrete adapters, and injects them into the use cases. Dependencies point inward: use cases do not know how the archive or PDF renderer is implemented.

This separation makes each class independently replaceable and testable, and keeps command-line, network, browser, and file-system concerns out of the post logic.

## Troubleshooting

- **`publication is required`**: Pass `--publication`/`--author`, use a full post URL with `--post`, set `publication` in a `--config` file, or run `--check-new` without `--publication` to scan every already-downloaded author folder.
- **`publication cannot be a post or note URL`**: You passed a `/p/...` post URL or `/note/...` URL to `--publication` or `--author`. Use `--post` for a specific post or note URL; passing it to the publication flag would otherwise select the whole archive/feed.
- **`bash: --check-new: command not found` or output printed twice**: The URL contains `&` (for example `?utm_source=...&utm_campaign=...`). Unquoted, the shell treats `&` as "run in the background" and everything after it becomes a new command. Quote the URL or drop the query string, since it is not used anyway: `--publication 'https://letters.example.com/?utm_source=...&utm_campaign=...' --check-new`, or simply `--publication https://letters.example.com --check-new`. If a background job is still running, list it with `jobs` and stop it with `kill %1` (or `kill <PID>`).
- **`archive HTTP 400`**: Confirm that `--publication` points to a valid Substack publication. The archive API rejects unsupported pagination parameters and page sizes above 25.
- **Browser does not start**: Make sure Chrome/Chromium is installed and that a display is available. On a headless server, run the command through `xvfb-run`.
- **Unlock keyring prompt**: Chromium is trying to use GNOME Keyring/KWallet to protect its temporary profile. The browser is launched with `--password-store=basic` and `--use-mock-keychain`, which avoid the prompt and are safe for this automation-only profile.
- **Some images are missing**: Image downloads are independent from article scraping. Failures are printed as warnings and the affected image is replaced with a note in the HTML. Re-running the command after fixing network access will use newly downloaded images.
- **A post keeps failing**: Inspect `<output>/<author>/errors.log` for the error type and backtrace. Use `--force` after fixing the problem to retry the file.
