export class ApplicationSubmittedEvent {
  constructor(
    public readonly applicationId: string,
    public readonly applicantName: string,
    public readonly income: number,
    public readonly debtAmount: number,
    public readonly creditScore: number,
    public readonly loanAmount: number,
    public readonly correlationId: string,
  ) {}
}
