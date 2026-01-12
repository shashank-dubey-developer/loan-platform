import { Injectable, Logger } from '@nestjs/common';
import { NotificationRepository } from '../repositories/notification.repository';
import { UnderwritingCompletedEvent } from '@loan-platform/events';
import { DecisionStatus } from '@loan-platform/domain';

@Injectable()
export class NotificationsService {
  private readonly logger = new Logger(NotificationsService.name);

  constructor(private readonly notificationRepository: NotificationRepository) {}

  async createNotification(event: UnderwritingCompletedEvent): Promise<void> {
    this.logger.log(
      `Creating notification for application ${event.applicationId} with correlation ${event.correlationId}`,
    );

    const message = this.buildMessage(event.decision, event.reason);

    await this.notificationRepository.create({
      applicationId: event.applicationId,
      decision: event.decision,
      message,
    });

    this.logger.log(`Notification created for application ${event.applicationId}`);
  }

  async getNotificationsByApplicationId(applicationId: string) {
    return this.notificationRepository.findByApplicationId(applicationId);
  }

  async getAllNotifications() {
    return this.notificationRepository.findAll();
  }

  private buildMessage(decision: DecisionStatus, reason: string): string {
    switch (decision) {
      case DecisionStatus.APPROVED:
        return `Congratulations! Your loan application has been approved. ${reason}`;
      case DecisionStatus.REJECTED:
        return `Unfortunately, your loan application has been rejected. Reason: ${reason}`;
      case DecisionStatus.MANUAL_REVIEW:
        return `Your loan application requires additional review. ${reason}. We'll contact you shortly.`;
      default:
        return `Your loan application status has been updated: ${reason}`;
    }
  }
}
