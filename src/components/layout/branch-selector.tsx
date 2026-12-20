'use client';

import { useRouter, useSearchParams } from 'next/navigation';
import { Building2 } from 'lucide-react';
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from '@/components/ui/select';

export interface BranchOption {
  id: string;
  name: string;
  code: string;
  is_headquarters: boolean;
}

interface BranchSelectorProps {
  branches: BranchOption[];
  canViewAllBranches: boolean;
}

export function BranchSelector({ branches, canViewAllBranches }: BranchSelectorProps) {
  const router = useRouter();
  const searchParams = useSearchParams();
  const currentBranch =
    searchParams.get('branch') ?? (canViewAllBranches ? 'all' : branches[0]?.id ?? '');

  function handleChange(value: string | null) {
    if (!value) return;
    const params = new URLSearchParams(searchParams.toString());
    params.set('branch', value);
    router.push(`?${params.toString()}`);
  }

  return (
    <div className="flex items-center gap-2">
      <Building2 className="h-4 w-4 text-primary" />
      <Select value={currentBranch} onValueChange={handleChange}>
        <SelectTrigger className="h-9 w-[230px] bg-white text-sm">
          <SelectValue placeholder="Select branch" />
        </SelectTrigger>
        <SelectContent>
          {canViewAllBranches && (
            <SelectItem value="all">All Branches (Organization)</SelectItem>
          )}
          {branches.map((branch) => (
            <SelectItem key={branch.id} value={branch.id}>
              {branch.code} — {branch.name}
              {branch.is_headquarters ? ' (HQ)' : ''}
            </SelectItem>
          ))}
        </SelectContent>
      </Select>
    </div>
  );
}
