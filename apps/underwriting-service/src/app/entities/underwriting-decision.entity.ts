import {
  Entity,
  PrimaryGeneratedColumn,
  Column,
  CreateDateColumn,
  UpdateDateColumn,
} from 'typeorm';
import { DecisionStatus } from '@loan-platform/domain';

@Entity('underwriting_decisions')
export class UnderwritingDecision {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ type: 'uuid' })
  applicationId: string;

  @Column({ type: 'varchar', length: 50 })
  decision: DecisionStatus;

  @Column({ type: 'text' })
  reason: string;

  @Column({ type: 'decimal', precision: 5, scale: 2, nullable: true })
  debtToIncomeRatio: number;

  @Column({ type: 'int', nullable: true })
  creditScore: number;

  @CreateDateColumn()
  createdAt: Date;

  @UpdateDateColumn()
  updatedAt: Date;
}
