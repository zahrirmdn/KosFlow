export type HttpErrorStatus = 400 | 401 | 403 | 404 | 409 | 422 | 429 | 500 | 503;

export class AppError extends Error {
  readonly statusCode: HttpErrorStatus;
  readonly code: string;
  readonly details?: Record<string, unknown>;

  constructor(
    statusCode: HttpErrorStatus,
    code: string,
    message: string,
    details?: Record<string, unknown>
  ) {
    super(message);
    this.name = 'AppError';
    this.statusCode = statusCode;
    this.code = code;
    this.details = details;
  }
}
