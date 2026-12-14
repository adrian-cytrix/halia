/// Local calendar day as yyyymmdd, for month and day buckets.
int localYyyymmdd(DateTime date) {
  final local = date.toLocal();
  return local.year * 10000 + local.month * 100 + local.day;
}
