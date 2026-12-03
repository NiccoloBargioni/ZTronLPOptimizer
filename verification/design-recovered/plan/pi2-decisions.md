| PI-06 | PI-06.4 adds one clause to `SPECIFICATION-v0.2.md` that records the interior point's import of the simplex. | Skip PI-06.4 if the specification is frozen; HANDBOOK decision 1 already records the import. |
| PI-07 | A fragile answer must carry a warning that contains "ill-conditioned", which is what README defect 9 promises. | The weaker test: exclude only the dense-column note. |
| PI-11 | Correct the comment in `ci.yml` (nothing sets `threads = 8`). | Run the sanitizer job with 8 workers; needs a test-support switch and is not designed. |
| PI-12 | PI-12.5 replaces the README paragraph "How current the tables are": its "within 1 %" figures have no command in the repository and cannot be measured again. | Keep the paragraph as history and add the date of the new run. |
