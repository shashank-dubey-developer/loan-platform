import { Controller, Get, Query, Logger } from '@nestjs/common';
import { ApiTags, ApiOperation, ApiQuery, ApiResponse } from '@nestjs/swagger';
import { NotificationsService } from '../services/notifications.service';

@ApiTags('notifications')
@Controller('notifications')
export class NotificationsController {
  private readonly logger = new Logger(NotificationsController.name);

  constructor(private readonly notificationsService: NotificationsService) {}

  @Get()
  @ApiOperation({ summary: 'Get notifications' })
  @ApiQuery({ name: 'applicationId', required: false })
  @ApiResponse({ status: 200, description: 'Notifications retrieved' })
  async getNotifications(@Query('applicationId') applicationId?: string) {
    if (applicationId) {
      return this.notificationsService.getNotificationsByApplicationId(applicationId);
    }
    return this.notificationsService.getAllNotifications();
  }
}
