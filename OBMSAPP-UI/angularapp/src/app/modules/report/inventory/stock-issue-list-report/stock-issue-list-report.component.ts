import { Component, OnInit } from '@angular/core';
import { Title } from '@angular/platform-browser';
import { environment } from '../../../../../environments/environment';
import { DomSanitizer, SafeResourceUrl } from '@angular/platform-browser';
import { FormBuilder, FormGroup, Validators } from '@angular/forms';
import { MastermoduleService } from '../../../../service/mastermodule.service';
import { InventoryService } from '../../../../service/inventory.service';
import { PayrollModuleService } from '../../../../service/payrollmodule.service';
import { UserAccessModel } from 'src/app/model/userAccesModel';
import { DatasharingService } from 'src/app/service/datasharing.service';

@Component({
  selector: 'app-stock-issue-list-report',
  templateUrl: './stock-issue-list-report.component.html',
  styleUrls: ['./stock-issue-list-report.component.css']
})
export class StockIssueListReportComponent implements OnInit {

  url: string = environment.baseReportUrl;
  urlSafe: SafeResourceUrl | undefined;
  currentUrl: string = 'Inventory/StockIssueListReport.aspx?';

  frm!: FormGroup;
  warehouseList: any[] = [];
  itemList:      any[] = [];
  employeeList:  any[] = [];   // full list (Staff + Guard)
  branchList:    any[] = [];   // branches for Branch type
  filteredPersonList: any[] = []; // filtered by selected type + search
  personSearch = '';

  currentUser: string  = '';
  errorMessage: string   = '';
  warningMessage: string = '';
  showLoadingSpinner: boolean = false;
  userAccessModel!: UserAccessModel;

  issueToTypeOptions = [
    { value: 'ALL',          label: 'All Types'    },
    { value: 'Staff',        label: 'Staff'        },
    { value: 'Guard',        label: 'Guard'        },
    { value: 'Other Guards', label: 'Other Guards' },
    { value: 'Branch',       label: 'Branch'       },
  ];

  constructor(
    public sanitizer: DomSanitizer,
    private _masterService: MastermoduleService,
    private service: InventoryService,
    private _payroll: PayrollModuleService,
    private fb: FormBuilder,
    private _dataService: DatasharingService,
    private titleService: Title) {
    this.currentUser = sessionStorage.getItem('username')!;
    this.url += this.currentUrl;
    this.url += 'LoginID=' + this.currentUser;

    const today        = new Date();
    const firstOfMonth = new Date(today.getFullYear(), today.getMonth(), 1);

    this.frm = this.fb.group({
      WarehouseID:  ['0'],
      IssueToType:  ['ALL'],
      IssuedToID:   ['0'],    // 0 = All (person or branch)
      ItemID:       ['0'],
      StartDate:    [firstOfMonth, Validators.required],
      EndDate:      [today,        Validators.required]
    });

    this.userAccessModel = {
      readAccess: false, updateAccess: false,
      deleteAccess: false, createAccess: false
    };
  }

  ngOnInit(): void {
    this.titleService.setTitle('Stock Issue Report');
    this.currentUser = sessionStorage.getItem('username')!;
    if (!this.currentUser || this.currentUser === 'null') {
      this._dataService.getUsername().subscribe(u => this.currentUser = u);
    }
    this.getUserAccessRights(this.currentUser, 'Stock Issue List Report');
  }

  getUserAccessRights(userName: string, screenName: string): void {
    this.showLoadingSpinner = true;
    this._masterService.getUserAccessRights(userName, screenName).subscribe(
      (data) => {
        if (data != null) {
          this.userAccessModel.readAccess   = data.Read;
          this.userAccessModel.deleteAccess = data.Delete;
          this.userAccessModel.updateAccess = data.Update;
          this.userAccessModel.createAccess = data.Create;

          if (this.userAccessModel.readAccess === true || this.currentUser === 'superadmin') {
            this.warningMessage = '';

            this.service.getWarehouseMasters(this.currentUser).subscribe((d: any[]) => {
              this.warehouseList = (d || []).filter((w: any) => w.IsActive);
            });

            this.service.GetReportHQMaster().subscribe((d: any) => {
              this.itemList = d || [];
            });

            // Load employee list (Staff + Guard) once — filter on type change
            this._payroll.getEmployeeList().subscribe({
              next: d => { this.employeeList = d || []; },
              error: () => {}
            });

            // Load branch list
            this._masterService.getBranchMasterList().subscribe((d: any[]) => {
              this.branchList = d || [];
            });

          } else {
            this.warningMessage = `Dear <B>${this.currentUser}</B>, <br>
              You do not have permissions to view this page. <br>
              Please contact your administrator.`;
          }
        }
        this.showLoadingSpinner = false;
      },
      () => { this.showLoadingSpinner = false; }
    );
  }

  // ── Type change handler ─────────────────────────────────────────────────
  onIssueToTypeChange(): void {
    this.frm.get('IssuedToID')?.setValue('0');
    this.personSearch = '';
    this.filterPersonList();
  }

  /** Current selected type */
  get issueType(): string {
    return this.frm.get('IssueToType')?.value || 'ALL';
  }

  /** Whether the person/branch sub-dropdown should be shown */
  get showPersonPicker(): boolean {
    return ['Staff', 'Guard', 'Other Guards', 'Branch'].includes(this.issueType);
  }

  /** Label for the sub-dropdown */
  get personPickerLabel(): string {
    if (this.issueType === 'Branch')       return 'Branch';
    if (this.issueType === 'Guard')        return 'Guard';
    if (this.issueType === 'Other Guards') return 'Other Guards';
    return 'Staff';
  }

  filterPersonList(): void {
    const type = this.issueType;
    const guardRoles      = ['Guard', 'Foreign Guard', 'FGuard'];
    const otherGuardRoles = ['Others', 'Other Guards'];
    const q = this.personSearch.toLowerCase();

    if (type === 'Staff') {
      let base = this.employeeList.filter((e: any) => e.EMP_ROLE === 'Staff');
      this.filteredPersonList = q
        ? base.filter((e: any) => (e.EMP_NAME || '').toLowerCase().includes(q) || (e.EMP_CODE || '').toLowerCase().includes(q))
        : base;
    } else if (type === 'Guard') {
      let base = this.employeeList.filter((e: any) => guardRoles.includes(e.EMP_ROLE));
      this.filteredPersonList = q
        ? base.filter((e: any) => (e.EMP_NAME || '').toLowerCase().includes(q) || (e.EMP_CODE || '').toLowerCase().includes(q))
        : base;
    } else if (type === 'Other Guards') {
      let base = this.employeeList.filter((e: any) => otherGuardRoles.includes(e.EMP_ROLE));
      this.filteredPersonList = q
        ? base.filter((e: any) => (e.EMP_NAME || '').toLowerCase().includes(q) || (e.EMP_CODE || '').toLowerCase().includes(q))
        : base;
    } else if (type === 'Branch') {
      this.filteredPersonList = q
        ? this.branchList.filter((b: any) => (b.Name || '').toLowerCase().includes(q) || (b.Code || '').toLowerCase().includes(q))
        : [...this.branchList];
    } else {
      this.filteredPersonList = [];
    }
  }

  onPersonSearch(val: string): void {
    this.personSearch = val;
    this.filterPersonList();
  }

  onPersonDropdownOpen(opened: boolean): void {
    if (opened) {
      this.personSearch = '';
      this.filterPersonList();
    }
  }

  // ── Submit ──────────────────────────────────────────────────────────────
  onSubmit(): void {
    this.errorMessage = '';

    if (this.frm.invalid) {
      this.frm.markAllAsTouched();
      return;
    }

    const raw  = this.frm.value;
    const from = new Date(raw.StartDate);
    const to   = new Date(raw.EndDate);

    if (from > to) {
      this.errorMessage = "The 'From' date must be before the 'To' date.";
      return;
    }

    let localURL = '';
    localURL += '&WarehouseID='  + (raw.WarehouseID || '0');
    localURL += '&IssueToType='  + (raw.IssueToType || 'ALL');
    localURL += '&IssuedToID='   + (raw.IssuedToID  || '0');
    localURL += '&ItemID='       + (raw.ItemID      || '0');
    localURL += '&StartDate='    + this.returnDate(raw.StartDate);
    localURL += '&EndDate='      + this.returnDate(raw.EndDate);

    this.urlSafe = this.sanitizer.bypassSecurityTrustResourceUrl(this.url + localURL);
  }

  onExportExcel(): void {
    if (this.frm.invalid) {
      this.frm.markAllAsTouched();
      return;
    }

    const raw  = this.frm.value;
    const from = new Date(raw.StartDate);
    const to   = new Date(raw.EndDate);

    if (from > to) {
      this.errorMessage = "The 'From' date must be before the 'To' date.";
      return;
    }

    this.errorMessage = '';

    const params = new URLSearchParams();
    params.set('LoginID',     this.currentUser          || '');
    params.set('WarehouseID', String(raw.WarehouseID    || 0));
    params.set('IssueToType', raw.IssueToType           || 'ALL');
    params.set('IssuedToID',  String(raw.IssuedToID     || 0));
    params.set('ItemID',      String(raw.ItemID         || 0));
    params.set('StartDate',   this.returnDate(raw.StartDate));
    params.set('EndDate',     this.returnDate(raw.EndDate));
    params.set('format',      'excel');

    const baseUrl = environment.baseReportUrl + 'Inventory/StockIssueListReport.aspx';
    window.open(baseUrl + '?' + params.toString(), '_blank');
  }

  onClear(): void {
    const today        = new Date();
    const firstOfMonth = new Date(today.getFullYear(), today.getMonth(), 1);
    this.frm.patchValue({
      WarehouseID: '0', IssueToType: 'ALL', IssuedToID: '0', ItemID: '0',
      StartDate: firstOfMonth, EndDate: today
    });
    this.filteredPersonList = [];
    this.personSearch       = '';
    this.urlSafe            = undefined;
    this.errorMessage       = '';
  }

  returnDate(date?: any): string {
    let currentDate = new Date();
    if (date) currentDate = new Date(date);
    const year  = currentDate.getFullYear();
    const month = String(currentDate.getMonth() + 1).padStart(2, '0');
    const day   = String(currentDate.getDate()).padStart(2, '0');
    return `${year}-${month}-${day}`;
  }
}
