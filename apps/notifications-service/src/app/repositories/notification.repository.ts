import { Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { Notification } from '../entities/notification.entity';

@Injectable()
export class NotificationRepository {
  constructor(
    @InjectRepository(Notification)
    private readonly repository: Repository<Notification>,
  ) {}

  async create(notification: Partial<Notification>): Promise<Notification> {
    const entity = this.repository.create(notification);
    return this.repository.save(entity);
  }

  async findByApplicationId(applicationId: string): Promise<Notification[]> {
    return this.repository.find({ where: { applicationId } });
  }

  async findAll(): Promise<Notification[]> {
    return this.repository.find();
  }
}
