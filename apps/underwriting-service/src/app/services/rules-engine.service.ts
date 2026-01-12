import { Injectable } from '@nestjs/common';
import { DecisionStatus } from '@loan-platform/domain';

export interface UnderwritingInput {
  income: number;
  debtAmount: number;
  creditScore: number;
  loanAmount: number;
}

export interface UnderwritingResult {
  decision: DecisionStatus;
  reason: string;
  debtToIncomeRatio: number;
}

@Injectable()
export class RulesEngineService {
  evaluate(input: UnderwritingInput): UnderwritingResult {
    const debtToIncomeRatio = ((input.debtAmount + input.loanAmount / 5) / input.income) * 100;

    if (input.creditScore < 600) {
      return {
        decision: DecisionStatus.REJECTED,
        reason: 'Credit score below minimum threshold (600)',
        debtToIncomeRatio,
      };
    }

    if (debtToIncomeRatio > 43) {
      return {
        decision: DecisionStatus.REJECTED,
        reason: `Debt-to-income ratio too high (${debtToIncomeRatio.toFixed(2)}% > 43%)`,
        debtToIncomeRatio,
      };
    }

    if (input.creditScore < 650 || debtToIncomeRatio > 38) {
      return {
        decision: DecisionStatus.MANUAL_REVIEW,
        reason: 'Borderline credit or DTI - requires manual review',
        debtToIncomeRatio,
      };
    }

    return {
      decision: DecisionStatus.APPROVED,
      reason: 'All criteria met',
      debtToIncomeRatio,
    };
  }
}
