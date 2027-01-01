// SPDX-License-Identifier: GPL-2.0
/*
 * On an AMD computer that is itself a virtual machine on Hyper-V, KVM leaves
 * the clearing of its guests' page mappings to the Hyper-V below it: a flush
 * by KVM then clears only what a guest's own page tables gave. This takes
 * that offer back before kvm_amd is loaded, so that each flush clears both.
 */
#include <linux/module.h>
#include <asm/mshyperv.h>

static u32 had;

static int __init full_flush_init(void)
{
	had = ms_hyperv.nested_features & HV_X64_NESTED_ENLIGHTENED_TLB;
	ms_hyperv.nested_features &= ~HV_X64_NESTED_ENLIGHTENED_TLB;
	pr_info("full_flush: Hyper-V's shortcut was %s, and is off\n", had ? "on offer" : "not on offer");
	return 0;
}

static void __exit full_flush_exit(void)
{
	ms_hyperv.nested_features |= had;
}

module_init(full_flush_init);
module_exit(full_flush_exit);
MODULE_LICENSE("GPL");
MODULE_DESCRIPTION("KVM on AMD on Hyper-V clears page mappings itself");
