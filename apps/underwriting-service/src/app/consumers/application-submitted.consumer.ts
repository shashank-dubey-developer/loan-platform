import { Processor, Process } from '@nestjs/bull';
import { Job } from 'bull';
import { Logger } from '@nestjs/common';
import { UnderwritingService } from '../services/underwriting.service';
import { ApplicationSubmittedEvent } from '@loan-platform/events';

@Processor('applications')
export class ApplicationSubmittedConsumer {
  private readonly logger = new Logger(ApplicationSubmittedConsumer.name);

  constructor(private readonly underwritingService: UnderwritingService) {}

  @Process('application-submitted')
  async handleApplicationSubmitted(job: Job<ApplicationSubmittedEvent>) {
    this.logger.log(`Processing job ${job.id} for application ${job.data.applicationId}`);
    
    try {
      await this.underwritingService.processApplication(job.data);
      this.logger.log(`Completed job ${job.id}`);
    } catch (error) {
      this.logger.error(`Failed to process job ${job.id}:`, error);
      throw error;
    }
  }
}
