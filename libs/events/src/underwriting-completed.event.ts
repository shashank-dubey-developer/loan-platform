import { DecisionStatus } from '@loan-platform/domain';

export class UnderwritingCompletedEvent {
  constructor(
    public readonly applicationId: string,
    public readonly decision: DecisionStatus,
    public readonly reason: string,
    public readonly correlationId: string,
  ) {}
}
