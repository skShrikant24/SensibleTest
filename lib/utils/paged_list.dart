/// Commits a page only after a successful fetch. A failed refresh or append
/// keeps the previous items and cursor so retry requests the same page.
class PagedList<T> {
  PagedList(this.id, {this.pageSize = 30});

  final String Function(T) id;
  final int pageSize;
  final _items = <String, T>{};
  int _page = 0;
  bool busy = false;
  bool hasMore = false;
  bool failed = false;
  bool appending = false;

  List<T> get items => _items.values.toList(growable: false);

  Future<void> load(
    Future<List<T>> Function(int page, int size) fetch, {
    bool more = false,
    bool Function()? continueLoading,
    void Function()? onChanged,
  }) async {
    if (busy || (more && !hasMore)) return;
    busy = true;
    failed = false;
    try {
      do {
        appending = more;
        onChanged?.call();
        final target = more ? _page + 1 : 1;
        final rows = await fetch(target, pageSize);
        final incoming = {for (final row in rows) id(row): row};
        // Stop automatic search if the server keeps returning the same page.
        if (more &&
            rows.length >= pageSize &&
            incoming.keys.every(_items.containsKey)) {
          throw const FormatException('Repeated page');
        }
        if (!more) _items.clear();
        _items.addAll(incoming);
        _page = target;
        hasMore = rows.length >= pageSize;
        more = true;
      } while (hasMore && (continueLoading?.call() ?? false));
    } on Exception {
      failed = true;
    } finally {
      busy = false;
      onChanged?.call();
    }
  }
}
