import { Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { Application } from '../entities/application.entity';

@Injectable()
export class ApplicationRepository {
  constructor(
    @InjectRepository(Application)
    private readonly repository: Repository<Application>,
  ) {}

  async create(application: Partial<Application>): Promise<Application> {
    const entity = this.repository.create(application);
    return this.repository.save(entity);
  }

  async findById(id: string): Promise<Application | null> {
    return this.repository.findOne({ where: { id } });
  }

  async findByIdempotencyKey(key: string): Promise<Application | null> {
    return this.repository.findOne({ where: { idempotencyKey: key } });
  }

  async save(application: Application): Promise<Application> {
    return this.repository.save(application);
  }
}
