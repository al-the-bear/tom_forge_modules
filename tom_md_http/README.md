# Tom Markdown HTTP

Lets the Markdown editor (`tom_md_editor`) edit a document that lives on a web
server instead of in a file. One class, `HttpDocumentProvider`, and its one
dependency, `http`.

```dart
import 'package:tom_md_http/tom_md_http.dart';

MdEditor(
  documentProvider: HttpDocumentProvider(
    url: 'https://docs.example.com/api/readme',
    headers: {'Authorization': 'Bearer $token'},
  ),
);
```

- **Open** sends `GET <url>` and shows the body. A 404 opens an empty
  document, which the first save creates. Any other status, or a server
  that cannot be reached, throws `HttpException`: `MdEditor` keeps what it
  showed, reports the failure through `onLoadFailed` and saves nothing to
  the provider until a load succeeds, so a failed load never overwrites the
  server's document.
- **Save** sends `PUT <url>` with the Markdown as the body
  (`Content-Type: text/markdown`); a status other than 2xx, or a server
  that cannot be reached, throws `HttpException`, which `MdEditor` reports
  through `onSaveFailed` and leaves the document dirty.
- An `HttpException` carries the text the user is shown (`text`, a `ForgeText` of this
  package's `lib/resources/tom_md_http_en.json`, resolved by the host under
  the scope it mounts the package in) and an English `message` for logs.
- The title is the URL's last non-empty path segment (none for a URL
  without one, so the host names the document); saving is always allowed; there
  is no live reload, so a change made on the server is seen when the
  document is opened again.

It does no conflict detection (the last `PUT` wins), no retry, no
authentication flow (the caller supplies the header) and no listing of
documents: it suits a simple REST endpoint for one document.

## License

BSD-3-Clause — see [LICENSE](LICENSE).
