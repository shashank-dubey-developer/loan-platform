import { Processor, Process } from '@nestjs/bull';
import { Job } from 'bull';
import { Logger } from '@nestjs/common';
import { NotificationsService } from '../services/notifications.service';
import { UnderwritingCompletedEvent } from '@loan-platform/events';

@Processor('underwriting')
export class UnderwritingCompletedConsumer {
  private readonly logger = new Logger(UnderwritingCompletedConsumer.name);

  constructor(private readonly notificationsService: NotificationsService) {}

  @Process('underwriting-completed')
  async handleUnderwritingCompleted(job: Job<UnderwritingCompletedEvent>) {
    this.logger.log(`Processing job ${job.id} for application ${job.data.applicationId}`);
    
    try {
      await this.notificationsService.createNotification(job.data);
      this.logger.log(`Completed job ${job.id}`);
    } catch (error) {
      this.logger.error(`Failed to process job ${job.id}:`, error);
      throw error;
    }
  }
}
