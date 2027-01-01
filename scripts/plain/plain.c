// SPDX-License-Identifier: GPL-2.0-only
/*
 * For a comparison in scripts/hunt.sh, on a throwaway computer that is itself a Hyper-V machine: hides from KVM that Hyper-V offers it a
 * shortcut for flushing its guests' page tables. Load it before kvm_amd. It gives nothing back when it is taken out.
 */
#include <linux/module.h>
#include <asm/mshyperv.h>

static int __init plain_init(void)
{
	pr_info("plain: nested features were %#x\n", ms_hyperv.nested_features);
	ms_hyperv.nested_features &= ~(HV_X64_NESTED_ENLIGHTENED_TLB | HV_X64_NESTED_DIRECT_FLUSH);
	return 0;
}

static void __exit plain_exit(void) { }

module_init(plain_init);
module_exit(plain_exit);
MODULE_DESCRIPTION("KVM without Hyper-V's shortcut for page table flushes");
MODULE_LICENSE("GPL");
