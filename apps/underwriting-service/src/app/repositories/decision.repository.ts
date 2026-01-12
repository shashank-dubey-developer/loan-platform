import { Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { UnderwritingDecision } from '../entities/underwriting-decision.entity';

@Injectable()
export class DecisionRepository {
  constructor(
    @InjectRepository(UnderwritingDecision)
    private readonly repository: Repository<UnderwritingDecision>,
  ) {}

  async create(decision: Partial<UnderwritingDecision>): Promise<UnderwritingDecision> {
    const entity = this.repository.create(decision);
    return this.repository.save(entity);
  }

  async findByApplicationId(applicationId: string): Promise<UnderwritingDecision | null> {
    return this.repository.findOne({ where: { applicationId } });
  }
}
