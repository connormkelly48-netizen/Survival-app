# ARK knowledge packs
These small text-only ARK summaries are original editorial notes under the project's MIT licence. Each article records its source, URL, author credit, revision and licence. These are not complete official manuals, clinical advice, or reviewed publications from those organisations.

- `starter.arkpack` is installed automatically in the app.
- `food.arkpack`, `power.arkpack`, and `learning.arkpack` are downloadable from ARK's Packs screen, or from this directory using GitHub's raw file download. Once imported, search and reading do not use the network.

## Pack format (v1)
UTF-8 newline-delimited JSON, extension `.arkpack`. The first line is an object containing `format: "ark-knowledge-v1"`, `id` (unique lowercase ID; `ark-start` reserved), `title`, `description`, `license`. Each subsequent line is one object containing `title`, `category`, `body` (plain text), `source`, `url` (HTTPS), `license`, `author`, `revision`. Maximum 64 MiB/20,000 articles per pack, 250,000 characters per article. Split longer books into chapters. The app builds a SQLite FTS4 index and stores it privately; imports are transactional and duplicate pack IDs are rejected. Removing a pack deletes its bookmarks. The app cannot verify correctness or licence claims for arbitrary imported packs.

Validate locally with `python3 scripts/build_knowledge_pack.py validate knowledge/*.arkpack`.

## Wikipedia
ARK does not natively open ZIM archives. Full or image-inclusive Wikipedia is available through the independent open-source [Kiwix catalogue](https://library.kiwix.org/) and its compatible readers. A text-only Wikipedia export can be converted into ARK packs using the supplied script:
1. Obtain a licensed English Wikipedia article dump at [Wikimedia dumps](https://dumps.wikimedia.org/enwiki/). Use [WikiExtractor](https://github.com/attardi/wikiextractor) (or a compatible extractor) locally to produce uncompressed JSONL records with `id`, `title` and `text`. Do not send private data to a public source.
2. Run `python3 scripts/build_knowledge_pack.py wikipedia /path/to/extracted-jsonl /path/to/packs --edition YYYY-MM-DD` (replace with actual dump date). This generates numbered `.arkpack` files, splits long articles, credits contributors, links to the original article/history and labels the CC BY-SA 4.0 licence. Extracted text loses formatting, images and some templates. Verify the source edition, article licensing and completeness before distributing; preserve licence notices and attribution.
3. Transfer selected packs to Android and import them in Knowledge. Import may require substantially more storage than the source files because of the index and file-picker temporary copies. No full dump is included and installing a complete Wikipedia-scale collection has not been tested.

## Other references
For books from Project Gutenberg or other publishers, check redistribution rights in your jurisdiction and provide accurate rights and attribution per article. Use only material you are authorised to import/distribute. ARK reads plain text packs, while its Documents tool can read individual PDFs and TXT/Markdown files.
