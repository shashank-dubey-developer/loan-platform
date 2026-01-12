import {
  Controller,
  Post,
  Get,
  Param,
  Body,
  Headers,
  Logger,
} from '@nestjs/common';
import { ApiTags, ApiOperation, ApiResponse, ApiHeader } from '@nestjs/swagger';
import { ApplicationsService } from '../services/applications.service';
import { CreateApplicationDto } from '../dto/create-application.dto';
import { CorrelationId } from '@loan-platform/common';

@ApiTags('applications')
@Controller('applications')
export class ApplicationsController {
  private readonly logger = new Logger(ApplicationsController.name);

  constructor(private readonly applicationsService: ApplicationsService) {}

  @Post()
  @ApiOperation({ summary: 'Create a new loan application' })
  @ApiResponse({ status: 201, description: 'Application created' })
  async createApplication(@Body() dto: CreateApplicationDto) {
    return this.applicationsService.createApplication(dto);
  }

  @Get(':id')
  @ApiOperation({ summary: 'Get application by ID' })
  @ApiResponse({ status: 200, description: 'Application found' })
  @ApiResponse({ status: 404, description: 'Application not found' })
  async getApplication(@Param('id') id: string) {
    return this.applicationsService.getApplicationById(id);
  }

  @Post(':id/submit')
  @ApiOperation({ summary: 'Submit application for underwriting' })
  @ApiHeader({ name: 'Idempotency-Key', required: false })
  @ApiResponse({ status: 200, description: 'Application submitted' })
  @ApiResponse({ status: 400, description: 'Application already submitted' })
  @ApiResponse({ status: 404, description: 'Application not found' })
  async submitApplication(
    @Param('id') id: string,
    @Headers('idempotency-key') idempotencyKey: string,
    @CorrelationId() correlationId: string,
  ) {
    this.logger.log(
      `Submitting application ${id} with correlation ${correlationId}`,
    );
    return this.applicationsService.submitApplication(
      id,
      idempotencyKey,
      correlationId,
    );
  }
}
