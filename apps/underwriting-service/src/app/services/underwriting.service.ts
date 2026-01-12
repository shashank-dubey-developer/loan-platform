import { Injectable, Logger } from '@nestjs/common';
import { InjectQueue } from '@nestjs/bull';
import { Queue } from 'bull';
import { RulesEngineService } from './rules-engine.service';
import { DecisionRepository } from '../repositories/decision.repository';
import { ApplicationSubmittedEvent, UnderwritingCompletedEvent } from '@loan-platform/events';

@Injectable()
export class UnderwritingService {
  private readonly logger = new Logger(UnderwritingService.name);

  constructor(
    private readonly rulesEngine: RulesEngineService,
    private readonly decisionRepository: DecisionRepository,
    @InjectQueue('underwriting') private readonly underwritingQueue: Queue,
  ) {}

  async processApplication(event: ApplicationSubmittedEvent): Promise<void> {
    this.logger.log(
      `Processing application ${event.applicationId} with correlation ${event.correlationId}`,
    );

    const existing = await this.decisionRepository.findByApplicationId(
      event.applicationId,
    );
    if (existing) {
      this.logger.warn(`Application ${event.applicationId} already processed`);
      return;
    }

    const result = this.rulesEngine.evaluate({
      income: event.income,
      debtAmount: event.debtAmount,
      creditScore: event.creditScore,
      loanAmount: event.loanAmount,
    });

    await this.decisionRepository.create({
      applicationId: event.applicationId,
      decision: result.decision,
      reason: result.reason,
      debtToIncomeRatio: result.debtToIncomeRatio,
      creditScore: event.creditScore,
    });

    const completedEvent = new UnderwritingCompletedEvent(
      event.applicationId,
      result.decision,
      result.reason,
      event.correlationId,
    );

    await this.underwritingQueue.add('underwriting-completed', completedEvent);

    this.logger.log(
      `Completed underwriting for ${event.applicationId}: ${result.decision}`,
    );
  }
}
