export class HttpError extends Error {
  constructor(
    public readonly statusCode: number,
    message: string,
  ) {
    super(message);
  }
}

export const notFound = (what = "Eintrag") => new HttpError(404, `${what} nicht gefunden`);
export const forbidden = () => new HttpError(403, "Kein Zugriff");
export const badRequest = (msg: string) => new HttpError(400, msg);
