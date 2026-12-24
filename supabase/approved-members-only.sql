-- 2026-12-24: kayıtlar yalnızca onaylı üyelere açık.
-- 1-5. bölümler canlı veritabanına uygulandı. 6. bölüm, dosya bağlantılarını /dosya
-- üzerinden veren sürüm yayına alındıktan SONRA çalıştırılır; önce çalışırsa indirme bozulur.

-- 1) Rol, onay durumu ve daire numarasını yalnızca yönetici (veya sunucu) değiştirir
CREATE OR REPLACE FUNCTION public.protect_profile_privileged_columns()
RETURNS trigger LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  IF current_user IN ('anon', 'authenticated')
     AND (NEW.role IS DISTINCT FROM OLD.role
          OR NEW.status IS DISTINCT FROM OLD.status
          OR NEW.apartment_no IS DISTINCT FROM OLD.apartment_no)
     AND NOT public.is_admin() THEN
    RAISE EXCEPTION 'Only admins can change role, status or apartment_no' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS protect_profile_privileged_columns ON public.profiles;
CREATE TRIGGER protect_profile_privileged_columns
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.protect_profile_privileged_columns();

-- 2) Yeni kayıt her zaman sakin ve onay bekliyor (metadata'daki rol dikkate alınmaz)
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
BEGIN
  INSERT INTO public.profiles (id, full_name, role, email, apartment_no, status)
  VALUES (NEW.id, COALESCE(NEW.raw_user_meta_data->>'full_name', NEW.email), 'resident',
          NEW.email, NEW.raw_user_meta_data->>'apartment_no', 'pending');
  RETURN NEW;
END;
$$;

-- 3) Girişsiz okuma kapalı
DROP POLICY IF EXISTS "income: anon can read" ON public.income;
DROP POLICY IF EXISTS "expenses: anon can read" ON public.expenses;

-- 4) Onaylı üye kontrolü
CREATE OR REPLACE FUNCTION public.is_approved_member()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = auth.uid() AND (status = 'approved' OR role = 'admin')
  );
$$;
REVOKE EXECUTE ON FUNCTION public.is_approved_member() FROM public, anon;
GRANT EXECUTE ON FUNCTION public.is_approved_member() TO authenticated, service_role;

-- 5) Okuma kuralları
ALTER POLICY "income: authenticated can read" ON public.income USING ((SELECT public.is_approved_member()));
ALTER POLICY "expenses: authenticated can read" ON public.expenses USING ((SELECT public.is_approved_member()));
ALTER POLICY "payments: authenticated read all" ON public.payments USING ((SELECT public.is_approved_member()));
ALTER POLICY "special_charge_payments: authenticated read" ON public.special_charge_payments USING ((SELECT public.is_approved_member()));
ALTER POLICY "special_charge_disbursements: authenticated read" ON public.special_charge_disbursements USING ((SELECT public.is_approved_member()));
ALTER POLICY "apartment_settings: authenticated read all" ON public.apartment_settings USING ((SELECT public.is_approved_member()));
ALTER POLICY "apartment_settings: residents read own" ON public.apartment_settings USING (
  (SELECT public.is_approved_member())
  AND apartment_no = (SELECT profiles.apartment_no FROM public.profiles WHERE profiles.id = auth.uid())
);
ALTER POLICY "Authenticated users can read documents" ON public.documents USING ((SELECT public.is_approved_member()));
ALTER POLICY "Authenticated users can read document files" ON storage.objects USING (bucket_id = 'documents' AND (SELECT public.is_approved_member()));
ALTER POLICY "budget_items: authenticated read" ON public.budget_items USING ((SELECT public.is_approved_member()));
ALTER POLICY "plans: authenticated read" ON public.plans USING ((SELECT public.is_approved_member()));
ALTER POLICY "plan_items: authenticated read" ON public.plan_items USING ((SELECT public.is_approved_member()));
ALTER POLICY "special_charges: authenticated read" ON public.special_charges USING ((SELECT public.is_approved_member()));
ALTER POLICY "special_charge_items: authenticated read" ON public.special_charge_items USING ((SELECT public.is_approved_member()));

-- 6) YAYINDAN SONRA: dosya deposunu herkese kapat
-- UPDATE storage.buckets SET public = false WHERE id = 'documents';
