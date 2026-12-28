import { of } from 'rxjs';
import { ProductsService } from '../../../../core/services/products/products.service';
import { ComponentFixture, TestBed } from '@angular/core/testing';

import { PopularProductsComponent } from './popular-products.component';

describe('PopularProductsComponent', () => {
  let component: PopularProductsComponent;
  let fixture: ComponentFixture<PopularProductsComponent>;

  beforeEach(async () => {
    await TestBed.configureTestingModule({
      providers: [{ provide: ProductsService, useValue: { getProduct: () => of({ data: [] }) } }],
      imports: [PopularProductsComponent],
    }).compileComponents();

    fixture = TestBed.createComponent(PopularProductsComponent);
    component = fixture.componentInstance;
    await fixture.whenStable();
  });

  it('should create', () => {
    expect(component).toBeTruthy();
  });
});
