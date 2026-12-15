export type ErrorCode =
  | 'unauthorized'
  | 'invalid_request'
  | 'invalid_image'
  | 'quota_exceeded'
  | 'rate_limited'
  | 'in_progress'
  | 'no_objects'
  | 'invalid_content'
  | 'provider_error'
  | 'timeout'
  | 'service_busy';

/** An error that maps to one HTTP answer; the message is safe to show. */
export class ApiError extends Error {
  constructor(
    readonly status: number,
    readonly code: ErrorCode,
    message: string,
    readonly extra: Record<string, unknown> = {},
  ) {
    super(message);
  }
}
