import { Injectable, NotFoundException, BadRequestException } from '@nestjs/common';
import { InjectQueue } from '@nestjs/bull';
import { Queue } from 'bull';
import { ApplicationRepository } from '../repositories/application.repository';
import { CreateApplicationDto } from '../dto/create-application.dto';
import { Application } from '../entities/application.entity';
import { Applicant } from '../entities/applicant.entity';
import { ApplicationStatus } from '@loan-platform/domain';
import { ApplicationSubmittedEvent } from '@loan-platform/events';

@Injectable()
export class ApplicationsService {
  constructor(
    private readonly applicationRepository: ApplicationRepository,
    @InjectQueue('applications') private readonly applicationsQueue: Queue,
  ) {}

  async createApplication(dto: CreateApplicationDto): Promise<Application> {
    const applicant = new Applicant();
    applicant.firstName = dto.firstName;
    applicant.lastName = dto.lastName;
    applicant.email = dto.email;
    applicant.annualIncome = dto.annualIncome;
    applicant.debtAmount = dto.debtAmount;
    applicant.creditScore = dto.creditScore;

    const application = await this.applicationRepository.create({
      status: ApplicationStatus.DRAFT,
      loanAmount: dto.loanAmount,
      applicant,
    });

    return application;
  }

  async getApplicationById(id: string): Promise<Application> {
    const application = await this.applicationRepository.findById(id);
    if (!application) {
      throw new NotFoundException(`Application with ID ${id} not found`);
    }
    return application;
  }

  async submitApplication(
    id: string,
    idempotencyKey: string,
    correlationId: string,
  ): Promise<Application> {
    if (idempotencyKey) {
      const existing = await this.applicationRepository.findByIdempotencyKey(
        idempotencyKey,
      );
      if (existing) {
        return existing;
      }
    }

    const application = await this.getApplicationById(id);

    if (application.status !== ApplicationStatus.DRAFT) {
      throw new BadRequestException(
        'Application has already been submitted',
      );
    }

    application.status = ApplicationStatus.SUBMITTED;
    if (idempotencyKey) {
      application.idempotencyKey = idempotencyKey;
    }

    const updated = await this.applicationRepository.save(application);

    const event = new ApplicationSubmittedEvent(
      updated.id,
      `${updated.applicant.firstName} ${updated.applicant.lastName}`,
      updated.applicant.annualIncome,
      updated.applicant.debtAmount,
      updated.applicant.creditScore,
      updated.loanAmount,
      correlationId,
    );

    await this.applicationsQueue.add('application-submitted', event);

    return updated;
  }
}
