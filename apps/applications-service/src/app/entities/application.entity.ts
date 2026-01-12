import {
  Entity,
  PrimaryGeneratedColumn,
  Column,
  CreateDateColumn,
  UpdateDateColumn,
  OneToOne,
  JoinColumn,
} from 'typeorm';
import { ApplicationStatus } from '@loan-platform/domain';
import { Applicant } from './applicant.entity';

@Entity('applications')
export class Application {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ type: 'varchar', length: 255 })
  status: ApplicationStatus;

  @Column({ type: 'decimal', precision: 12, scale: 2 })
  loanAmount: number;

  @Column({ type: 'varchar', length: 100, nullable: true })
  idempotencyKey: string;

  @OneToOne(() => Applicant, { cascade: true, eager: true })
  @JoinColumn()
  applicant: Applicant;

  @CreateDateColumn()
  createdAt: Date;

  @UpdateDateColumn()
  updatedAt: Date;
}
