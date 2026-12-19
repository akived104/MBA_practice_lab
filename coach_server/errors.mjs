/** An error whose message is safe to show to the student. */
export class RequestError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}
