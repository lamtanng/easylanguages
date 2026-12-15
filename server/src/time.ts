export type Clock = () => Date;

/** Calendar day (YYYY-MM-DD) of [at] in [timeZone]. */
export function dayKey(at: Date, timeZone: string): string {
  return new Intl.DateTimeFormat('en-CA', {
    timeZone,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(at);
}

/** The first instant of the next calendar day in [timeZone]. */
export function nextReset(at: Date, timeZone: string): Date {
  const today = dayKey(at, timeZone);
  let low = at.getTime();
  let high = low + 26 * 3_600_000; // a day is never longer than 25h
  // `low` is always still today and `high` already tomorrow, so narrowing to
  // one millisecond lands exactly on local midnight.
  while (high - low > 1) {
    const mid = Math.floor((low + high) / 2);
    if (dayKey(new Date(mid), timeZone) === today) low = mid;
    else high = mid;
  }
  return new Date(high);
}
