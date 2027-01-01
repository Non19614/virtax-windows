// SPDX-License-Identifier: GPL-2.0
/*
 * Windows holds interrupts back by writing their priority to CR8. On AMD,
 * KVM looks at each such write only while an interrupt waits. Otherwise it
 * lets the guest write, and reads the value from the VMCB at the next exit.
 * Where that value does not arrive, an interrupt is given to a guest that
 * held it back. This has KVM look at every write.
 *
 * svm_update_cr8_intercept(vcpu, tpr, irr) asks for the writes when the
 * waiting interrupt is held back (tpr >= irr), and does nothing else with
 * the two numbers. So they are set to ones for which it always does.
 */
#include <linux/kprobes.h>
#include <linux/module.h>

static unsigned long asked;
module_param(asked, ulong, 0444);
MODULE_PARM_DESC(asked, "How often KVM was made to look at the writes");

static int look(struct kprobe *probe, struct pt_regs *regs)
{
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
