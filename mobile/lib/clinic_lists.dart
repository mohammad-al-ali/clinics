/// The pick lists a clinic may add its own entries to (D99); the value is the path under /api/clinic-lists.
enum ListKind {
  procedure('procedures'),
  disease('diseases'),
  allergy('allergies'),
  area('areas'),
  occupation('occupations');

  const ListKind(this.path);
  final String path;
}
