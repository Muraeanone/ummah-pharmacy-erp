import { createClient } from '@/lib/supabase/server';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Badge } from '@/components/ui/badge';
import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow,
} from '@/components/ui/table';

export default async function BranchesPage() {
  const supabase = await createClient();
  const { data: branches } = await supabase
    .from('branches')
    .select('id, code, name, address, city, is_headquarters, is_active')
    .order('code');

  return (
    <div className="space-y-6">
      <div>
        <h1 className="text-2xl font-semibold tracking-tight">Branches</h1>
        <p className="text-sm text-muted-foreground">
          Manage physical pharmacy locations. Headquarters designation is optional.
        </p>
      </div>

      <Card className="bg-white">
        <CardHeader>
          <CardTitle className="text-base">Branch Directory</CardTitle>
        </CardHeader>
        <CardContent>
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Code</TableHead>
                <TableHead>Name</TableHead>
                <TableHead>Address</TableHead>
                <TableHead>Role</TableHead>
                <TableHead>Status</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {(branches ?? []).map((b) => (
                <TableRow key={b.id}>
                  <TableCell className="font-mono text-xs">{b.code}</TableCell>
                  <TableCell className="font-medium">{b.name}</TableCell>
                  <TableCell className="text-muted-foreground">{b.address}</TableCell>
                  <TableCell>
                    {b.is_headquarters ? (
                      <Badge variant="default">HQ</Badge>
                    ) : (
                      <Badge variant="outline">Branch</Badge>
                    )}
                  </TableCell>
                  <TableCell>
                    <Badge variant={b.is_active ? 'secondary' : 'destructive'}>
                      {b.is_active ? 'Active' : 'Inactive'}
                    </Badge>
                  </TableCell>
                </TableRow>
              ))}
              {(!branches || branches.length === 0) && (
                <TableRow>
                  <TableCell colSpan={5} className="text-center text-muted-foreground">
                    No branches found. Run the SQL migration to seed the initial branch.
                  </TableCell>
                </TableRow>
              )}
            </TableBody>
          </Table>
        </CardContent>
      </Card>
    </div>
  );
}
