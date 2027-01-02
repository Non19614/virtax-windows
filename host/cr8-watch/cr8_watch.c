// SPDX-License-Identifier: GPL-2.0
/*
 * Windows holds interrupts back by writing their priority to CR8. On AMD,
 * KVM looks at each such write only while an interrupt waits. Otherwise it
 * lets the guest write, and reads the value from the VMCB at the next exit.
 * Where that value does not arrive, an interrupt is given to a guest that
 * held it back. This has KVM look at every write of a processor that began to
 * run less than `ms` milliseconds ago, as one put back from a saved state has. Each
 * look costs an exit, and a busy Windows writes CR8 all the time, so it is
 * not done for good.
 *
 * svm_update_cr8_intercept(vcpu, tpr, irr) asks for the writes when the
 * waiting interrupt is held back (tpr >= irr), and does nothing else with
 * the two numbers. So they are set to ones for which it always does.
 */
#include <linux/kprobes.h>
#include <linux/module.h>
#include <linux/sched.h>
#include <linux/timekeeping.h>

static unsigned long asked;
module_param(asked, ulong, 0444);
MODULE_PARM_DESC(asked, "How often KVM was made to look at the writes");

static unsigned int ms = 1000;
module_param(ms, uint, 0644);
MODULE_PARM_DESC(ms, "For how many milliseconds after a processor's thread began; 0 is for good");

static bool off;
module_param(off, bool, 0644);
MODULE_PARM_DESC(off, "Look at none, to compare");

static int look(struct kprobe *probe, struct pt_regs *regs)
{
	if (off)
		return 0;
	/* KVM calls it on the processor's own thread, which is as old as the run. */
	if (ms && ktime_get_boottime_ns() - current->start_boottime > (u64)ms * NSEC_PER_MSEC)
		return 0;
	regs->si = 15; /* tpr */
	regs->dx = 0; /* irr */
	asked++;
	return 0;
}

static struct kprobe probe = {
	.symbol_name = "svm_update_cr8_intercept",
	.pre_handler = look,
};

static int __init cr8_watch_init(void)
{
	int error = register_kprobe(&probe);

	if (error)
		pr_err("cr8_watch: no svm_update_cr8_intercept to look at (%d): is kvm_amd loaded?\n", error);
	return error;
}

static void __exit cr8_watch_exit(void)
{
	unregister_kprobe(&probe);
}

module_init(cr8_watch_init);
module_exit(cr8_watch_exit);
MODULE_LICENSE("GPL");
MODULE_DESCRIPTION("KVM on AMD looks at every write to CR8 by a guest");
MODULE_SOFTDEP("pre: kvm_amd");
