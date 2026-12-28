import { of } from 'rxjs';
import { CategoriesService } from '../../../../core/services/categories/categories.service';
import { ComponentFixture, TestBed } from '@angular/core/testing';

import { PopularCategoriesComponent } from './popular-categories.component';

describe('PopularCategoriesComponent', () => {
  let component: PopularCategoriesComponent;
  let fixture: ComponentFixture<PopularCategoriesComponent>;

  beforeEach(async () => {
    await TestBed.configureTestingModule({
      providers: [{ provide: CategoriesService, useValue: { getGategories: () => of({ data: [] }) } }],
      imports: [PopularCategoriesComponent],
    }).compileComponents();

    fixture = TestBed.createComponent(PopularCategoriesComponent);
    component = fixture.componentInstance;
    await fixture.whenStable();
  });

  it('should create', () => {
    expect(component).toBeTruthy();
  });
});
