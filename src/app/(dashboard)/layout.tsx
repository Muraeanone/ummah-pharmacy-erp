export const instant = false;

import { redirect } from 'next/navigation';
import Link from 'next/link';
import {
  LayoutDashboard,
  Building2,
  Users,
  Settings,
  ShieldCheck,
  LogOut,
} from 'lucide-react';
import { createClient } from '@/lib/supabase/server';
import { BranchSelector } from '@/components/layout/branch-selector';
import { Button } from '@/components/ui/button';

const navItems = [
  { href: '/dashboard', label: 'Dashboard', icon: LayoutDashboard },
  { href: '/branches', label: 'Branches', icon: Building2 },
  { href: '/users', label: 'Users & Roles', icon: Users },
  { href: '/settings', label: 'Settings', icon: Settings },
  { href: '/audit-logs', label: 'Audit Logs', icon: ShieldCheck },
];

export default async function DashboardLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) {
    redirect('/login');
  }

  const { data: profile } = await supabase
    .from('user_profiles')
    .select('full_name, email, roles(name, can_view_all_branches)')
    .eq('id', user.id)
    .single();

  const { data: branches } = await supabase
    .from('branches')
    .select('id, name, code, is_headquarters')
    .eq('is_active', true)
    .order('name');

  const canViewAllBranches =
    (profile?.roles as { can_view_all_branches?: boolean } | null)
      ?.can_view_all_branches ?? false;

  async function signOut() {
    'use server';
    const sb = await createClient();
    await sb.auth.signOut();
    redirect('/login');
  }

  return (
    <div className="flex min-h-screen bg-background">
      <aside className="hidden w-64 flex-col border-r bg-white md:flex">
        <div className="flex h-16 items-center gap-2 border-b px-6">
          <div className="flex h-8 w-8 items-center justify-center rounded-md bg-primary text-sm font-bold text-primary-foreground">
            U
          </div>
          <div>
            <p className="text-sm font-semibold leading-none text-foreground">
              Ummah Pharmacy
            </p>
            <p className="mt-0.5 text-[11px] text-muted-foreground">
              Enterprise ERP
            </p>
          </div>
        </div>

        <nav className="flex-1 space-y-1 p-3">
          {navItems.map((item) => (
            <Link
              key={item.href}
              href={item.href}
              className="flex items-center gap-3 rounded-md px-3 py-2 text-sm font-medium text-muted-foreground transition-colors hover:bg-secondary hover:text-primary"
            >
              <item.icon className="h-4 w-4" />
              {item.label}
            </Link>
          ))}
        </nav>

        <div className="border-t p-3">
          <form action={signOut}>
            <Button
              type="submit"
              variant="ghost"
              className="w-full justify-start gap-3 text-muted-foreground hover:text-destructive"
            >
              <LogOut className="h-4 w-4" />
              Sign out
            </Button>
          </form>
        </div>
      </aside>

      <div className="flex flex-1 flex-col">
        <header className="flex h-16 items-center justify-between border-b bg-white px-6">
          <BranchSelector
            branches={branches ?? []}
            canViewAllBranches={canViewAllBranches}
          />
          <div className="flex items-center gap-3 text-right">
            <div>
              <p className="text-sm font-medium leading-none">
                {profile?.full_name ?? user.email}
              </p>
              <p className="mt-1 text-xs text-muted-foreground">
                {(profile?.roles as { name?: string } | null)?.name ?? 'Staff'}
              </p>
            </div>
          </div>
        </header>

        <main className="flex-1 p-6">{children}</main>
      </div>
    </div>
  );
}
