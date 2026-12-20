import { revalidatePath } from 'next/cache';
import { createClient } from '@/lib/supabase/server';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Label } from '@/components/ui/label';
import { Input } from '@/components/ui/input';
import { Button } from '@/components/ui/button';

export default async function SettingsPage() {
  const supabase = await createClient();
  const { data: settings } = await supabase
    .from('organization_settings')
    .select('*')
    .single();

  async function saveSettings(formData: FormData) {
    'use server';
    const sb = await createClient();
    const { data: current } = await sb
      .from('organization_settings')
      .select('organization_id')
      .single();

    if (!current) return;

    await sb
      .from('organization_settings')
      .update({
        country: String(formData.get('country') ?? 'Ethiopia'),
        city: String(formData.get('city') ?? 'Addis Ababa'),
        currency_code: String(formData.get('currency_code') ?? 'ETB'),
        currency_symbol: String(formData.get('currency_symbol') ?? 'Br'),
        timezone: String(formData.get('timezone') ?? 'Africa/Addis_Ababa'),
        initial_business_location: String(formData.get('initial_business_location') ?? ''),
        updated_at: new Date().toISOString(),
      })
      .eq('organization_id', current.organization_id);

    revalidatePath('/settings');
  }

  return (
    <div className="space-y-6">
      <div>
        <h1 className="text-2xl font-semibold tracking-tight">Settings</h1>
        <p className="text-sm text-muted-foreground">
          Regional, currency, and localization defaults for your organization.
        </p>
      </div>

      <Card className="max-w-2xl bg-white">
        <CardHeader>
          <CardTitle className="text-base">Localization</CardTitle>
          <CardDescription>
            Defaults to Ethiopia / Addis Ababa / ETB (Br) / Africa/Addis_Ababa.
          </CardDescription>
        </CardHeader>
        <CardContent>
          <form action={saveSettings} className="grid gap-4 md:grid-cols-2">
            <div className="space-y-2">
              <Label htmlFor="country">Country</Label>
              <Input id="country" name="country" defaultValue={settings?.country ?? 'Ethiopia'} />
            </div>
            <div className="space-y-2">
              <Label htmlFor="city">City</Label>
              <Input id="city" name="city" defaultValue={settings?.city ?? 'Addis Ababa'} />
            </div>
            <div className="space-y-2">
              <Label htmlFor="currency_code">Currency Code</Label>
              <Input id="currency_code" name="currency_code" defaultValue={settings?.currency_code ?? 'ETB'} />
            </div>
            <div className="space-y-2">
              <Label htmlFor="currency_symbol">Currency Symbol</Label>
              <Input id="currency_symbol" name="currency_symbol" defaultValue={settings?.currency_symbol ?? 'Br'} />
            </div>
            <div className="space-y-2 md:col-span-2">
              <Label htmlFor="timezone">Timezone</Label>
              <Input id="timezone" name="timezone" defaultValue={settings?.timezone ?? 'Africa/Addis_Ababa'} />
            </div>
            <div className="space-y-2 md:col-span-2">
              <Label htmlFor="initial_business_location">Initial Business Location</Label>
              <Input
                id="initial_business_location"
                name="initial_business_location"
                defaultValue={
                  settings?.initial_business_location ??
                  'Arat Menta, near Tero Usman Ibn Affan Mosque'
                }
              />
            </div>
            <div className="md:col-span-2">
              <Button type="submit">Save Localization Settings</Button>
            </div>
          </form>
        </CardContent>
      </Card>
    </div>
  );
}
