    expect(receiptForm, contains('_branches = branches'));
    expect(receiptForm, contains('_cashBoxes = cashBoxes'));
    expect(receiptForm, contains('_costCenters = costCenters'));
    expect(receiptForm, contains('_periods = periods'));
,    // Reference lists are used to reject stale filter selections before
    // accepting an offline voucher draft.
    expect(receiptForm, contains('!branches.any((branch) => branch.id == branchId)'));
    expect(receiptForm, contains('!cashBoxes.any((cashBox) => cashBox.id == cashBoxId)'));
    expect(receiptForm, contains('!costCenters.any((center) => center.id == costCenterId)'));
    expect(receiptForm, contains('!periods.any((period) => period.id == periodId)'));
