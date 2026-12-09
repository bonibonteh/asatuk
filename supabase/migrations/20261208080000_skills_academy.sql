-- NOTE: applied live in parts (skills_academy_a_schema, _b_functions, _c_guard_hardening, _d_complete_partial_refund, _e_my_bookings). This file mirrors the final state.
-- ASA TUK Skills Academy: instructors, courses, bookings, ledger, audit. Payments stay OFF until a policy version is adopted and enabled.
-- Chapters use the existing values: 'Architecture' (Architects Chapter), 'Urban Planning' (Planners Chapter), 'Association' (central).

-- ---------- helpers ----------
create or replace function private.ac_admin() returns boolean language sql stable security definer set search_path=public as $$
 select exists(select 1 from admin_users where user_id=auth.uid() and role='admin' and not is_suspended) $$;
create or replace function private.ac_oversight() returns boolean language sql stable security definer set search_path=public as $$
 select private.ac_admin() or exists(select 1 from council_role_assignments where user_id=auth.uid() and is_active and chapter='Association' and can_manage_academics) $$;
create or replace function private.ac_team(p_chapter text) returns boolean language sql stable security definer set search_path=public as $$
 select private.ac_oversight() or exists(select 1 from council_role_assignments where user_id=auth.uid() and is_active and chapter=p_chapter and (docket='Academic' or can_manage_academics)) $$;
create or replace function private.ac_sg(p_chapter text) returns boolean language sql stable security definer set search_path=public as $$
 select private.ac_admin() or exists(select 1 from council_role_assignments where user_id=auth.uid() and is_active and chapter=p_chapter and role_title ilike 'secretary general%') $$;
create or replace function private.ac_fin(p_chapter text) returns boolean language sql stable security definer set search_path=public as $$
 select private.ac_admin() or exists(select 1 from council_role_assignments where user_id=auth.uid() and is_active and chapter in (p_chapter,'Association') and (can_manage_finance or docket='Treasury')) $$;
create or replace function private.ac_staff(p_chapter text) returns boolean language sql stable security definer set search_path=public as $$
 select private.ac_team(p_chapter) or private.ac_sg(p_chapter) or private.ac_fin(p_chapter) $$;
create or replace function private.ac_internal() returns boolean language sql stable as $$ select coalesce(current_setting('academy.internal',true),'')='1' and current_user not in ('authenticated','anon') $$;
create or replace function private.ac_audit(p_action text, p_entity text, p_id uuid, p_chapter text, p_detail jsonb default '{}') returns void language plpgsql security definer set search_path=public as $$
begin insert into academy_audit_logs(actor,action,entity,entity_id,chapter,detail) values(auth.uid(),p_action,p_entity,p_id,p_chapter,coalesce(p_detail,'{}')); end$$;
create or replace function private.ac_notify(p_user uuid, p_title text, p_body text, p_link text default null) returns void language plpgsql security definer set search_path=public as $$
begin if p_user is not null then insert into academy_notifications(user_id,title,body,link) values(p_user,p_title,p_body,p_link); end if; end$$;
create or replace function private.ac_notify_roles(p_chapter text, p_sg boolean, p_title text, p_body text) returns void language plpgsql security definer set search_path=public as $$
begin
 insert into academy_notifications(user_id,title,body,link)
 select distinct ca.user_id,p_title,p_body,'academy-workspace.html' from council_role_assignments ca
 where ca.is_active and ca.chapter=p_chapter and ((p_sg and ca.role_title ilike 'secretary general%') or (not p_sg and (ca.docket='Academic' or ca.can_manage_academics)));
end$$;
create or replace function private.ac_append_only() returns trigger language plpgsql as $$ begin raise exception '% is append-only', tg_table_name; end$$;
create or replace function private.ac_lock_internal() returns trigger language plpgsql as $$ begin if tg_op='UPDATE' and not private.ac_internal() then raise exception 'Use the approved workflow to change this record'; end if; return coalesce(new,old); end$$;

create sequence if not exists academy_app_seq; create sequence if not exists academy_book_seq; create sequence if not exists academy_cert_seq;

-- ---------- tables ----------
create table if not exists academy_categories(id uuid primary key default gen_random_uuid(), name text not null unique, chapter text not null check (chapter in ('Architecture','Urban Planning')), architects_only boolean not null default false, active boolean not null default true, created_at timestamptz default now());
create table if not exists academy_profiles(user_id uuid primary key references auth.users on delete cascade, full_name text not null, phone text, institution text, learner_type text not null default 'external' check (learner_type in ('member','tuk_student','graduate','external')), programme text, is_member boolean not null default false, chapter text check (chapter in ('Architecture','Urban Planning')), created_at timestamptz default now(), updated_at timestamptz default now());
create table if not exists academy_policy_versions(id uuid primary key default gen_random_uuid(), version int not null unique, commission_pct numeric(5,2) not null default 10 check (commission_pct between 0 and 50), adopted boolean not null default false, adopted_at timestamptz, payments_enabled boolean not null default false, notes text, created_by uuid, created_at timestamptz default now(), check (not payments_enabled or adopted));
create table if not exists academy_instructor_applications(id uuid primary key default gen_random_uuid(), ref text unique, user_id uuid not null references auth.users on delete cascade, chapter text check (chapter in ('Architecture','Urban Planning')), category_id uuid references academy_categories, status text not null default 'draft' check (status in ('draft','submitted','pending_academic_review','more_info','revision_requested','pending_sg','approved','rejected','awaiting_acceptance','active','suspended','withdrawn')),
 full_name text, email text, phone text, institution text, applicant_status text, qualifications text, professional_quals text, experience_years int, teaching_experience text, portfolio_url text, sample_projects text,
 course_title text, course_description text, intended_learners text, entry_skills text, level text default 'beginner' check (level in ('beginner','intermediate','advanced')), proposed_fee numeric(12,2) check (proposed_fee>=0), duration_hours numeric(6,1), sessions int, class_size int, format text check (format in ('online','physical','hybrid')), proposed_dates text, availability text, requirements text, outcomes text, outline text, motivation text, extra text,
 submitted_at timestamptz, created_at timestamptz default now(), updated_at timestamptz default now());
create table if not exists academy_instructor_documents(id uuid primary key default gen_random_uuid(), application_id uuid not null references academy_instructor_applications on delete cascade, user_id uuid not null, kind text not null default 'supporting', name text, path text not null unique, created_at timestamptz default now());
create table if not exists academy_academic_reviews(id uuid primary key default gen_random_uuid(), application_id uuid not null references academy_instructor_applications on delete cascade, chapter text not null, reviewer_id uuid not null, recommendation text not null check (recommendation in ('approve','reject','revise','more_info')), recommended_fee numeric(12,2), assessment text not null, created_at timestamptz default now());
create table if not exists academy_approval_decisions(id uuid primary key default gen_random_uuid(), application_id uuid not null references academy_instructor_applications on delete cascade, chapter text not null, decided_by uuid not null, decision text not null check (decision in ('approve','reject','revise')), approved_fee numeric(12,2), commission_pct numeric(5,2), policy_version int, justification text not null, exception_reason text, created_at timestamptz default now());
create table if not exists academy_correspondence(id uuid primary key default gen_random_uuid(), application_id uuid references academy_instructor_applications on delete cascade, user_id uuid not null, chapter text, kind text not null, subject text not null, body text not null, created_by uuid, created_at timestamptz default now(), read_at timestamptz);
create table if not exists academy_instructor_profiles(user_id uuid primary key references auth.users on delete cascade, display_name text not null, bio text, photo_url text, chapter text, skills text[] default '{}', portfolio_url text, verified boolean not null default false, status text not null default 'pending' check (status in ('pending','active','suspended')), created_at timestamptz default now(), updated_at timestamptz default now());
create table if not exists academy_courses(id uuid primary key default gen_random_uuid(), application_id uuid unique references academy_instructor_applications, instructor_id uuid not null references auth.users, chapter text not null check (chapter in ('Architecture','Urban Planning')), category_id uuid references academy_categories, title text not null, description text, level text default 'beginner', format text, duration_hours numeric(6,1), class_size int, approved_fee numeric(12,2) not null check (approved_fee>=0), commission_pct numeric(5,2) not null, policy_version int, requirements text, outcomes text, outline text, thumbnail_url text, architects_only boolean not null default false,
 status text not null default 'awaiting_acceptance' check (status in ('awaiting_acceptance','active','suspended','closed')), accepted_at timestamptz, created_at timestamptz default now(), updated_at timestamptz default now());
create table if not exists academy_sessions(id uuid primary key default gen_random_uuid(), course_id uuid not null references academy_courses on delete cascade, starts_at timestamptz not null, ends_at timestamptz, capacity int not null default 20 check (capacity>0), venue text, join_link text, created_at timestamptz default now());
create table if not exists academy_materials(id uuid primary key default gen_random_uuid(), course_id uuid not null references academy_courses on delete cascade, title text not null, url text not null, created_at timestamptz default now());
create table if not exists academy_bookings(id uuid primary key default gen_random_uuid(), ref text unique not null, course_id uuid not null references academy_courses, session_id uuid references academy_sessions, user_id uuid not null references auth.users, chapter text not null, amount numeric(12,2) not null, commission_pct numeric(5,2) not null, policy_version int,
 status text not null default 'pending_payment' check (status in ('pending_payment','payment_processing','paid','enrolled','waitlisted','cancelled','refund_requested','partially_refunded','refunded','completed','disputed')), expires_at timestamptz, created_at timestamptz default now(), updated_at timestamptz default now());
create unique index if not exists academy_bookings_one_active on academy_bookings(course_id,user_id) where status not in ('cancelled','refunded');
create table if not exists academy_payments(id uuid primary key default gen_random_uuid(), booking_id uuid not null references academy_bookings, provider text not null, provider_ref text not null unique, amount numeric(12,2) not null, status text not null default 'verified', verified_by uuid, verified_at timestamptz default now(), created_at timestamptz default now());
create table if not exists academy_commission_ledger(id uuid primary key default gen_random_uuid(), booking_id uuid not null references academy_bookings, payment_id uuid references academy_payments, chapter text not null, instructor_id uuid not null, entry_type text not null check (entry_type in ('sale','refund')), gross numeric(12,2) not null, commission numeric(12,2) not null, instructor_share numeric(12,2) not null, commission_pct numeric(5,2) not null, policy_version int, created_at timestamptz default now());
create table if not exists academy_refunds(id uuid primary key default gen_random_uuid(), booking_id uuid not null references academy_bookings, amount numeric(12,2) not null check (amount>0), reason text, processed_by uuid, created_at timestamptz default now());
create table if not exists academy_payouts(id uuid primary key default gen_random_uuid(), instructor_id uuid not null, chapter text not null, amount numeric(12,2) not null, reference text, status text not null default 'paid' check (status in ('eligible','approved','paid')), approved_by uuid, created_at timestamptz default now());
create table if not exists academy_progress(booking_id uuid primary key references academy_bookings on delete cascade, percent int not null default 0 check (percent between 0 and 100), attended int not null default 0, completed_at timestamptz, updated_at timestamptz default now());
create table if not exists academy_reviews(id uuid primary key default gen_random_uuid(), booking_id uuid not null unique references academy_bookings, course_id uuid not null references academy_courses, user_id uuid not null, rating int not null check (rating between 1 and 5), comment text, hidden boolean not null default false, created_at timestamptz default now());
create table if not exists academy_certificates(id uuid primary key default gen_random_uuid(), ref text unique not null, booking_id uuid unique not null references academy_bookings, user_id uuid not null, learner_name text not null, course_title text not null, instructor_name text, issued_at timestamptz default now());
create table if not exists academy_notifications(id uuid primary key default gen_random_uuid(), user_id uuid not null, title text not null, body text, link text, read_at timestamptz, created_at timestamptz default now());
create table if not exists academy_audit_logs(id uuid primary key default gen_random_uuid(), actor uuid, action text not null, entity text, entity_id uuid, chapter text, detail jsonb default '{}', created_at timestamptz default now());
create table if not exists academy_support_requests(id uuid primary key default gen_random_uuid(), user_id uuid not null, kind text default 'help' check (kind in ('help','dispute','refund','complaint')), subject text not null, message text, status text not null default 'open' check (status in ('open','investigating','resolved')), booking_id uuid, created_at timestamptz default now());

-- seed
insert into academy_categories(name,chapter,architects_only) values
 ('Building Information Modelling (BIM)','Architecture',true),('Autodesk Revit','Architecture',true),('ArchiCAD','Architecture',true),('AutoCAD','Architecture',false),('SketchUp','Architecture',false),('Lumion / Enscape / Twinmotion','Architecture',false),('Architectural rendering & visualisation','Architecture',false),('Adobe Creative Suite for architects','Architecture',false),('Model making','Architecture',false),('Architectural design technology','Architecture',false),
 ('GIS','Urban Planning',false),('QGIS','Urban Planning',false),('Spatial analysis','Urban Planning',false),('Land-use mapping','Urban Planning',false),('Urban planning software','Urban Planning',false),('Transportation planning tools','Urban Planning',false),('Urban design tools','Urban Planning',false),('Regional & environmental planning','Urban Planning',false),('Data analysis for planning','Urban Planning',false),('Mapping & spatial presentation','Urban Planning',false)
on conflict (name) do nothing;
insert into academy_policy_versions(version,commission_pct,adopted,payments_enabled,notes) values (1,10,false,false,'PROPOSED 10% ASA TUK facilitation commission. Not adopted: requires Council adoption and financial/legal review before live payments.') on conflict (version) do nothing;

-- ---------- guards ----------
create or replace function private.ac_app_guard() returns trigger language plpgsql as $$
declare cat record;
begin
 if new.category_id is not null then select chapter into cat from academy_categories where id=new.category_id; new.chapter:=cat.chapter; end if;
 if tg_op='INSERT' then
  new.ref:=coalesce(new.ref,'ASA-INS-'||to_char(now(),'YYYY')||'-'||lpad(nextval('academy_app_seq')::text,4,'0'));
  if not private.ac_internal() then new.status:='draft'; end if;
 else
  new.updated_at:=now();
  if not private.ac_internal() then
   if new.ref is distinct from old.ref or new.user_id is distinct from old.user_id or new.submitted_at is distinct from old.submitted_at then raise exception 'Protected fields cannot be changed'; end if;
   if new.status is distinct from old.status and new.status not in ('draft','withdrawn') then raise exception 'Use Submit to send your application'; end if;
  end if;
 end if;
 return new;
end$$;
drop trigger if exists ac_app_guard on academy_instructor_applications;
create trigger ac_app_guard before insert or update on academy_instructor_applications for each row execute function private.ac_app_guard();

create or replace function private.ac_course_guard() returns trigger language plpgsql as $$
begin
 if tg_op='UPDATE' then new.updated_at:=now();
  if not private.ac_internal() and (new.approved_fee,new.commission_pct,new.chapter,new.category_id,new.status,new.title,new.instructor_id,new.architects_only,new.duration_hours,new.class_size,new.policy_version,new.application_id,new.accepted_at) is distinct from (old.approved_fee,old.commission_pct,old.chapter,old.category_id,old.status,old.title,old.instructor_id,old.architects_only,old.duration_hours,old.class_size,old.policy_version,old.application_id,old.accepted_at) then
   raise exception 'Material changes (fee, category, title, outcomes, status) need chapter re-approval'; end if;
 end if; return new; end$$;
drop trigger if exists ac_course_guard on academy_courses;
create trigger ac_course_guard before update on academy_courses for each row execute function private.ac_course_guard();

create or replace function private.ac_iprof_guard() returns trigger language plpgsql as $$
begin
 if tg_op='INSERT' and not private.ac_internal() then new.verified:=false; new.status:='pending'; end if;
 if tg_op='UPDATE' then new.updated_at:=now(); if not private.ac_internal() and (new.verified,new.status,new.chapter) is distinct from (old.verified,old.status,old.chapter) then raise exception 'Verification is managed by the chapter'; end if; end if;
 return new; end$$;
drop trigger if exists ac_iprof_guard on academy_instructor_profiles;
create trigger ac_iprof_guard before insert or update on academy_instructor_profiles for each row execute function private.ac_iprof_guard();

create trigger ac_append_only_rev before update or delete on academy_academic_reviews for each row execute function private.ac_append_only();
create trigger ac_append_only_dec before update or delete on academy_approval_decisions for each row execute function private.ac_append_only();
create trigger ac_append_only_led before update or delete on academy_commission_ledger for each row execute function private.ac_append_only();
create trigger ac_append_only_aud before update or delete on academy_audit_logs for each row execute function private.ac_append_only();
create trigger ac_append_only_pay before update or delete on academy_payments for each row execute function private.ac_append_only();
create trigger ac_append_only_ref before update or delete on academy_refunds for each row execute function private.ac_append_only();
create trigger ac_append_only_po before update or delete on academy_payouts for each row execute function private.ac_append_only();
create trigger ac_lock_book before update on academy_bookings for each row execute function private.ac_lock_internal();
create trigger ac_lock_prog before update on academy_progress for each row execute function private.ac_lock_internal();
create trigger ac_lock_cert before update on academy_certificates for each row execute function private.ac_lock_internal();

-- ---------- RLS ----------
do $$ declare t text; begin
 foreach t in array array['academy_categories','academy_profiles','academy_policy_versions','academy_instructor_applications','academy_instructor_documents','academy_academic_reviews','academy_approval_decisions','academy_correspondence','academy_instructor_profiles','academy_courses','academy_sessions','academy_materials','academy_bookings','academy_payments','academy_commission_ledger','academy_refunds','academy_payouts','academy_progress','academy_reviews','academy_certificates','academy_notifications','academy_audit_logs','academy_support_requests'] loop
  execute format('alter table %I enable row level security',t);
 end loop;
end$$;

create policy ac_cat_read on academy_categories for select using (active);
create policy ac_cat_admin on academy_categories for all to authenticated using (private.ac_oversight()) with check (private.ac_oversight());
create policy ac_pol_read on academy_policy_versions for select using (true);
create policy ac_prof_own on academy_profiles for select to authenticated using (user_id=auth.uid());
create policy ac_prof_ins on academy_profiles for insert to authenticated with check (user_id=auth.uid());
create policy ac_prof_upd on academy_profiles for update to authenticated using (user_id=auth.uid()) with check (user_id=auth.uid());

create policy ac_app_sel on academy_instructor_applications for select to authenticated using (user_id=auth.uid() or private.ac_staff(chapter));
create policy ac_app_ins on academy_instructor_applications for insert to authenticated with check (user_id=auth.uid());
create policy ac_app_upd on academy_instructor_applications for update to authenticated using (user_id=auth.uid() and status in ('draft','more_info','revision_requested')) with check (user_id=auth.uid() and status in ('draft','withdrawn','more_info','revision_requested'));
create policy ac_doc_sel on academy_instructor_documents for select to authenticated using (user_id=auth.uid() or exists(select 1 from academy_instructor_applications a where a.id=application_id and private.ac_team(a.chapter) or exists(select 1 from academy_instructor_applications a2 where a2.id=application_id and private.ac_sg(a2.chapter))));
create policy ac_doc_ins on academy_instructor_documents for insert to authenticated with check (user_id=auth.uid() and exists(select 1 from academy_instructor_applications a where a.id=application_id and a.user_id=auth.uid()));
create policy ac_doc_del on academy_instructor_documents for delete to authenticated using (user_id=auth.uid());
create policy ac_rev_sel on academy_academic_reviews for select to authenticated using (private.ac_team(chapter) or private.ac_sg(chapter));
create policy ac_dec_sel on academy_approval_decisions for select to authenticated using (private.ac_team(chapter) or private.ac_sg(chapter) or private.ac_fin(chapter));
create policy ac_corr_sel on academy_correspondence for select to authenticated using (user_id=auth.uid() or private.ac_staff(chapter));
create policy ac_corr_upd on academy_correspondence for update to authenticated using (user_id=auth.uid()) with check (user_id=auth.uid());
create policy ac_ip_own on academy_instructor_profiles for select to authenticated using (user_id=auth.uid() or private.ac_staff(chapter));
create policy ac_ip_ins on academy_instructor_profiles for insert to authenticated with check (user_id=auth.uid());
create policy ac_ip_upd on academy_instructor_profiles for update to authenticated using (user_id=auth.uid()) with check (user_id=auth.uid());
create policy ac_course_sel on academy_courses for select to authenticated using (instructor_id=auth.uid() or private.ac_staff(chapter));
create policy ac_course_upd on academy_courses for update to authenticated using (instructor_id=auth.uid() and status='active') with check (instructor_id=auth.uid());
create policy ac_sess_sel on academy_sessions for select to authenticated using (exists(select 1 from academy_courses c where c.id=course_id and (c.instructor_id=auth.uid() or private.ac_staff(c.chapter))));
create policy ac_sess_w on academy_sessions for all to authenticated using (exists(select 1 from academy_courses c where c.id=course_id and c.instructor_id=auth.uid() and c.status='active')) with check (exists(select 1 from academy_courses c where c.id=course_id and c.instructor_id=auth.uid() and c.status='active'));
create policy ac_mat_sel on academy_materials for select to authenticated using (exists(select 1 from academy_courses c where c.id=course_id and (c.instructor_id=auth.uid() or private.ac_staff(c.chapter))) or exists(select 1 from academy_bookings b where b.course_id=academy_materials.course_id and b.user_id=auth.uid() and b.status in ('enrolled','completed','paid')));
create policy ac_mat_w on academy_materials for all to authenticated using (exists(select 1 from academy_courses c where c.id=course_id and c.instructor_id=auth.uid())) with check (exists(select 1 from academy_courses c where c.id=course_id and c.instructor_id=auth.uid()));
create policy ac_book_sel on academy_bookings for select to authenticated using (user_id=auth.uid() or exists(select 1 from academy_courses c where c.id=course_id and c.instructor_id=auth.uid()) or private.ac_staff(chapter));
create policy ac_pay_sel on academy_payments for select to authenticated using (exists(select 1 from academy_bookings b where b.id=booking_id and (b.user_id=auth.uid() or private.ac_fin(b.chapter))));
create policy ac_led_sel on academy_commission_ledger for select to authenticated using (instructor_id=auth.uid() or private.ac_fin(chapter) or private.ac_sg(chapter));
create policy ac_ref_sel on academy_refunds for select to authenticated using (exists(select 1 from academy_bookings b where b.id=booking_id and (b.user_id=auth.uid() or private.ac_fin(b.chapter))));
create policy ac_po_sel on academy_payouts for select to authenticated using (instructor_id=auth.uid() or private.ac_fin(chapter));
create policy ac_prog_sel on academy_progress for select to authenticated using (exists(select 1 from academy_bookings b where b.id=booking_id and (b.user_id=auth.uid() or exists(select 1 from academy_courses c where c.id=b.course_id and c.instructor_id=auth.uid()) or private.ac_staff(b.chapter))));
create policy ac_rev2_sel on academy_reviews for select using (not hidden);
create policy ac_rev2_ins on academy_reviews for insert to authenticated with check (user_id=auth.uid() and exists(select 1 from academy_bookings b where b.id=booking_id and b.user_id=auth.uid() and b.status='completed' and b.course_id=academy_reviews.course_id));
create policy ac_cert_sel on academy_certificates for select to authenticated using (user_id=auth.uid() or private.ac_oversight());
create policy ac_not_sel on academy_notifications for select to authenticated using (user_id=auth.uid());
create policy ac_not_upd on academy_notifications for update to authenticated using (user_id=auth.uid()) with check (user_id=auth.uid());
create policy ac_aud_sel on academy_audit_logs for select to authenticated using (private.ac_staff(chapter) or (chapter is null and private.ac_oversight()));
create policy ac_sup_sel on academy_support_requests for select to authenticated using (user_id=auth.uid() or private.ac_oversight());
create policy ac_sup_ins on academy_support_requests for insert to authenticated with check (user_id=auth.uid());

-- ---------- workflow functions ----------
create or replace function public.academy_submit_application(p_id uuid) returns text language plpgsql security definer set search_path=public as $$
declare a academy_instructor_applications;
begin
 select * into a from academy_instructor_applications where id=p_id and user_id=auth.uid();
 if not found then raise exception 'Application not found'; end if;
 if a.status not in ('draft','more_info','revision_requested') then raise exception 'This application cannot be submitted now'; end if;
 if a.category_id is null or coalesce(a.full_name,'')='' or coalesce(a.course_title,'')='' or coalesce(a.course_description,'')='' or a.proposed_fee is null or a.format is null or coalesce(a.qualifications,'')='' then raise exception 'Please complete name, category, course title, description, qualifications, format and proposed fee'; end if;
 perform set_config('academy.internal','1',true);
 update academy_instructor_applications set status='pending_academic_review', submitted_at=coalesce(submitted_at,now()) where id=p_id;
 insert into academy_correspondence(application_id,user_id,chapter,kind,subject,body) values(p_id,a.user_id,a.chapter,'received','Application received: '||a.ref,'Your instructor application '||a.ref||' for "'||a.course_title||'" has been received and routed to the '||case a.chapter when 'Architecture' then 'Architects' else 'Planners' end||' Chapter Academic Team for review.');
 perform private.ac_notify_roles(a.chapter,false,'New instructor application '||a.ref,a.course_title||' is awaiting academic review.');
 perform private.ac_audit('application_submitted','application',p_id,a.chapter,jsonb_build_object('ref',a.ref));
 return a.ref;
end$$;

create or replace function public.academy_review(p_app uuid, p_recommendation text, p_fee numeric, p_assessment text) returns void language plpgsql security definer set search_path=public as $$
declare a academy_instructor_applications; ns text;
begin
 select * into a from academy_instructor_applications where id=p_app;
 if not found then raise exception 'Application not found'; end if;
 if not private.ac_team(a.chapter) then raise exception 'Not permitted for this chapter'; end if;
 if a.user_id=auth.uid() then raise exception 'You cannot review your own application'; end if;
 if a.status<>'pending_academic_review' then raise exception 'Application is not awaiting academic review'; end if;
 if p_recommendation not in ('approve','reject','revise','more_info') then raise exception 'Invalid recommendation'; end if;
 if coalesce(btrim(p_assessment),'')='' then raise exception 'An assessment is required'; end if;
 perform set_config('academy.internal','1',true);
 insert into academy_academic_reviews(application_id,chapter,reviewer_id,recommendation,recommended_fee,assessment) values(p_app,a.chapter,auth.uid(),p_recommendation,p_fee,btrim(p_assessment));
 ns:=case p_recommendation when 'revise' then 'revision_requested' when 'more_info' then 'more_info' else 'pending_sg' end;
 update academy_instructor_applications set status=ns where id=p_app;
 if ns in ('revision_requested','more_info') then
  insert into academy_correspondence(application_id,user_id,chapter,kind,subject,body,created_by) values(p_app,a.user_id,a.chapter,case ns when 'more_info' then 'more_info' else 'revision' end,case ns when 'more_info' then 'More information required: ' else 'Revision requested: ' end||a.ref,btrim(p_assessment),auth.uid());
  perform private.ac_notify(a.user_id,'Action needed on '||a.ref,btrim(p_assessment),'skills-academy.html#apply');
 else perform private.ac_notify_roles(a.chapter,true,'Decision needed: '||a.ref,'Academic recommendation recorded for "'||a.course_title||'".'); end if;
 perform private.ac_audit('academic_review','application',p_app,a.chapter,jsonb_build_object('recommendation',p_recommendation,'fee',p_fee));
end$$;

create or replace function public.academy_decide(p_app uuid, p_decision text, p_fee numeric, p_justification text, p_exception text default null) returns void language plpgsql security definer set search_path=public as $$
declare a academy_instructor_applications; pol academy_policy_versions; has_rev boolean; fee numeric; cm numeric; ao boolean; cid uuid; sub text;
begin
 select * into a from academy_instructor_applications where id=p_app;
 if not found then raise exception 'Application not found'; end if;
 if not private.ac_sg(a.chapter) then raise exception 'Only the chapter Secretary General can make the final decision'; end if;
 if a.user_id=auth.uid() then raise exception 'You cannot decide your own application'; end if;
 if a.status not in ('pending_sg','pending_academic_review') then raise exception 'Application is not awaiting a decision'; end if;
 if p_decision not in ('approve','reject','revise') then raise exception 'Invalid decision'; end if;
 if coalesce(btrim(p_justification),'')='' then raise exception 'A justification is required'; end if;
 select exists(select 1 from academy_academic_reviews where application_id=p_app) into has_rev;
 if not has_rev and coalesce(btrim(p_exception),'')='' then raise exception 'No academic recommendation exists. Record an exception reason to proceed.'; end if;
 select * into pol from academy_policy_versions order by version desc limit 1;
 fee:=coalesce(p_fee,a.proposed_fee);
 perform set_config('academy.internal','1',true);
 insert into academy_approval_decisions(application_id,chapter,decided_by,decision,approved_fee,commission_pct,policy_version,justification,exception_reason) values(p_app,a.chapter,auth.uid(),p_decision,case when p_decision='approve' then fee end,pol.commission_pct,pol.version,btrim(p_justification),nullif(btrim(coalesce(p_exception,'')),''));
 if p_decision='approve' then
  select architects_only into ao from academy_categories where id=a.category_id;
  insert into academy_courses(application_id,instructor_id,chapter,category_id,title,description,level,format,duration_hours,class_size,approved_fee,commission_pct,policy_version,requirements,outcomes,outline,architects_only)
  values(p_app,a.user_id,a.chapter,a.category_id,a.course_title,a.course_description,a.level,a.format,a.duration_hours,a.class_size,fee,pol.commission_pct,pol.version,a.requirements,a.outcomes,a.outline,coalesce(ao,false))
  on conflict (application_id) do update set approved_fee=excluded.approved_fee,commission_pct=excluded.commission_pct,policy_version=excluded.policy_version,status='awaiting_acceptance' returning id into cid;
  insert into academy_instructor_profiles(user_id,display_name,chapter,portfolio_url,bio) values(a.user_id,coalesce(a.full_name,'Instructor'),a.chapter,a.portfolio_url,a.teaching_experience) on conflict (user_id) do nothing;
  update academy_instructor_applications set status='awaiting_acceptance' where id=p_app;
  sub:='Application approved: '||a.ref;
  insert into academy_correspondence(application_id,user_id,chapter,kind,subject,body,created_by) values(p_app,a.user_id,a.chapter,'approved',sub,
   'Dear '||coalesce(a.full_name,'Instructor')||E',\n\nApplication reference: '||a.ref||E'\nChapter: '||case a.chapter when 'Architecture' then 'Architects' else 'Planners' end||E'\nCourse: '||a.course_title||E'\nProposed fee: KSh '||coalesce(a.proposed_fee,0)||E'\nApproved fee: KSh '||fee||E'\nASA TUK facilitation commission ('||pol.commission_pct||E'%): KSh '||round(fee*pol.commission_pct/100,2)||E'\nInstructor earnings: KSh '||(fee-round(fee*pol.commission_pct/100,2))||E'\nDuration/format: '||coalesce(a.duration_hours::text,'-')||' hours, '||coalesce(a.format,'-')||E'\n\nDecision: '||btrim(p_justification)||E'\n\nTo publish, open Skills Academy > My Teaching Studio and accept the approved fee and commission terms. The commission is a proposed ASA TUK facilitation policy (version '||pol.version||') and is not a government tax; payment collection starts only after Council adoption.',auth.uid());
  perform private.ac_notify(a.user_id,'Approved: please accept terms','Review the approved fee and accept the terms to publish "'||a.course_title||'".','skills-academy.html#teach');
 elsif p_decision='reject' then
  update academy_instructor_applications set status='rejected' where id=p_app;
  insert into academy_correspondence(application_id,user_id,chapter,kind,subject,body,created_by) values(p_app,a.user_id,a.chapter,'rejected','Application outcome: '||a.ref,'Your application was not approved. '||btrim(p_justification),auth.uid());
  perform private.ac_notify(a.user_id,'Application outcome '||a.ref,'Your application was not approved. See your correspondence.','skills-academy.html#teach');
 else
  update academy_instructor_applications set status='revision_requested' where id=p_app;
  insert into academy_correspondence(application_id,user_id,chapter,kind,subject,body,created_by) values(p_app,a.user_id,a.chapter,'revision','Revision requested: '||a.ref,btrim(p_justification)||case when p_fee is not null then E'\nSuggested fee: KSh '||p_fee else '' end,auth.uid());
  perform private.ac_notify(a.user_id,'Revision requested '||a.ref,btrim(p_justification),'skills-academy.html#teach');
 end if;
 perform private.ac_audit('sg_decision','application',p_app,a.chapter,jsonb_build_object('decision',p_decision,'fee',fee,'exception',p_exception));
end$$;

create or replace function public.academy_accept_terms(p_course uuid) returns void language plpgsql security definer set search_path=public as $$
declare c academy_courses;
begin
 select * into c from academy_courses where id=p_course and instructor_id=auth.uid();
 if not found then raise exception 'Course not found'; end if;
 if c.status<>'awaiting_acceptance' then raise exception 'Terms already accepted or course not approved'; end if;
 perform set_config('academy.internal','1',true);
 update academy_courses set status='active', accepted_at=now() where id=p_course;
 update academy_instructor_applications set status='active' where id=c.application_id;
 update academy_instructor_profiles set verified=true,status='active' where user_id=auth.uid();
 perform private.ac_audit('terms_accepted','course',p_course,c.chapter,jsonb_build_object('fee',c.approved_fee,'commission_pct',c.commission_pct,'policy_version',c.policy_version));
end$$;

create or replace function public.academy_set_course_status(p_course uuid, p_status text, p_reason text default null) returns void language plpgsql security definer set search_path=public as $$
declare c academy_courses;
begin
 select * into c from academy_courses where id=p_course; if not found then raise exception 'Course not found'; end if;
 if not private.ac_sg(c.chapter) then raise exception 'Only the chapter Secretary General can suspend or reactivate'; end if;
 if p_status not in ('active','suspended','closed') then raise exception 'Invalid status'; end if;
 perform set_config('academy.internal','1',true);
 update academy_courses set status=p_status where id=p_course;
 perform private.ac_notify(c.instructor_id,'Course '||p_status,c.title||' is now '||p_status||coalesce(': '||p_reason,''),'skills-academy.html#teach');
 perform private.ac_audit('course_'||p_status,'course',p_course,c.chapter,jsonb_build_object('reason',p_reason));
end$$;

create or replace function public.academy_set_policy(p_pct numeric, p_adopt boolean, p_payments boolean, p_notes text) returns int language plpgsql security definer set search_path=public as $$
declare v int;
begin
 if not private.ac_admin() then raise exception 'Only an administrator can change the commission policy'; end if;
 select coalesce(max(version),0)+1 into v from academy_policy_versions;
 insert into academy_policy_versions(version,commission_pct,adopted,adopted_at,payments_enabled,notes,created_by) values(v,p_pct,p_adopt,case when p_adopt then now() end,p_adopt and p_payments,p_notes,auth.uid());
 perform private.ac_audit('policy_version','policy',null,null,jsonb_build_object('version',v,'pct',p_pct,'adopted',p_adopt,'payments',p_adopt and p_payments));
 return v;
end$$;

create or replace function public.academy_book(p_course uuid, p_session uuid) returns text language plpgsql security definer set search_path=public as $$
declare c academy_courses; s academy_sessions; pr academy_profiles; taken int; r text; st text;
begin
 if auth.uid() is null then raise exception 'Sign in required'; end if;
 select * into pr from academy_profiles where user_id=auth.uid();
 if not found then raise exception 'Complete your learner profile before booking'; end if;
 select * into c from academy_courses where id=p_course and status='active';
 if not found then raise exception 'This course is not open for booking'; end if;
 if c.instructor_id=auth.uid() then raise exception 'You cannot book your own course'; end if;
 if c.architects_only and pr.chapter is distinct from 'Architecture' then raise exception 'This course is restricted to Architects Chapter learners'; end if;
 select * into s from academy_sessions where id=p_session and course_id=p_course and starts_at>now();
 if not found then raise exception 'Choose an available upcoming session'; end if;
 select count(*) into taken from academy_bookings where session_id=p_session and (status in ('payment_processing','paid','enrolled','completed') or (status='pending_payment' and expires_at>now()));
 if taken>=s.capacity then raise exception 'This session is full'; end if;
 if exists(select 1 from academy_bookings where course_id=p_course and user_id=auth.uid() and status not in ('cancelled','refunded')) then raise exception 'You already have a booking for this course'; end if;
 r:='ASA-BK-'||to_char(now(),'YYMM')||'-'||lpad(nextval('academy_book_seq')::text,5,'0');
 st:=case when c.approved_fee=0 then 'enrolled' else 'pending_payment' end;
 perform set_config('academy.internal','1',true);
 insert into academy_bookings(ref,course_id,session_id,user_id,chapter,amount,commission_pct,policy_version,status,expires_at) values(r,p_course,p_session,auth.uid(),c.chapter,c.approved_fee,c.commission_pct,c.policy_version,st,now()+interval '24 hours');
 if st='enrolled' then insert into academy_progress(booking_id) select id from academy_bookings where ref=r; end if;
 perform private.ac_notify(auth.uid(),'Booking received '||r,case st when 'enrolled' then 'You are enrolled in '||c.title else 'Complete payment to confirm your seat for '||c.title end,'skills-academy.html#learning');
 perform private.ac_notify(c.instructor_id,'New booking',c.title||' has a new booking ('||r||')','skills-academy.html#teach');
 return r;
end$$;

create or replace function public.academy_cancel_booking(p_booking uuid) returns void language plpgsql security definer set search_path=public as $$
begin
 perform set_config('academy.internal','1',true);
 update academy_bookings set status='cancelled',updated_at=now() where id=p_booking and user_id=auth.uid() and status='pending_payment';
 if not found then raise exception 'Only unpaid bookings can be cancelled here. Request a refund via support.'; end if;
end$$;

create or replace function public.academy_verify_payment(p_booking uuid, p_provider text, p_ref text, p_amount numeric) returns void language plpgsql security definer set search_path=public as $$
declare b academy_bookings; c academy_courses; pay uuid; com numeric; pol academy_policy_versions;
begin
 select * into b from academy_bookings where id=p_booking; if not found then raise exception 'Booking not found'; end if;
 if not private.ac_fin(b.chapter) then raise exception 'Only authorised finance officials can verify payments'; end if;
 select * into pol from academy_policy_versions order by version desc limit 1;
 if not pol.payments_enabled then raise exception 'Payment collection is not enabled: the commission policy has not been adopted by the Council'; end if;
 if b.status not in ('pending_payment','payment_processing') then raise exception 'Booking is not awaiting payment'; end if;
 if p_amount<>b.amount then raise exception 'Amount does not match the booking (KSh %)',b.amount; end if;
 select * into c from academy_courses where id=b.course_id;
 perform set_config('academy.internal','1',true);
 insert into academy_payments(booking_id,provider,provider_ref,amount,verified_by) values(p_booking,p_provider,btrim(p_ref),p_amount,auth.uid()) returning id into pay;
 com:=round(p_amount*b.commission_pct/100,2);
 insert into academy_commission_ledger(booking_id,payment_id,chapter,instructor_id,entry_type,gross,commission,instructor_share,commission_pct,policy_version) values(p_booking,pay,b.chapter,c.instructor_id,'sale',p_amount,com,p_amount-com,b.commission_pct,b.policy_version);
 update academy_bookings set status='enrolled',updated_at=now() where id=p_booking;
 insert into academy_progress(booking_id) values(p_booking) on conflict do nothing;
 perform private.ac_notify(b.user_id,'Payment confirmed',c.title||' enrolment confirmed ('||b.ref||')','skills-academy.html#learning');
 perform private.ac_notify(c.instructor_id,'Payment received',b.ref||' paid; your share is KSh '||(p_amount-com),'skills-academy.html#teach');
 perform private.ac_audit('payment_verified','booking',p_booking,b.chapter,jsonb_build_object('provider',p_provider,'ref',p_ref,'amount',p_amount,'commission',com));
end$$;

create or replace function public.academy_refund(p_booking uuid, p_amount numeric, p_reason text) returns void language plpgsql security definer set search_path=public as $$
declare b academy_bookings; paid numeric; refunded numeric; c academy_courses; com numeric;
begin
 select * into b from academy_bookings where id=p_booking; if not found then raise exception 'Booking not found'; end if;
 if not private.ac_fin(b.chapter) then raise exception 'Only authorised finance officials can process refunds'; end if;
 select coalesce(sum(amount),0) into paid from academy_payments where booking_id=p_booking;
 select coalesce(sum(amount),0) into refunded from academy_refunds where booking_id=p_booking;
 if p_amount<=0 or p_amount>paid-refunded then raise exception 'Refund exceeds the remaining paid amount (KSh %)',paid-refunded; end if;
 select * into c from academy_courses where id=b.course_id;
 com:=round(p_amount*b.commission_pct/100,2);
 perform set_config('academy.internal','1',true);
 insert into academy_refunds(booking_id,amount,reason,processed_by) values(p_booking,p_amount,p_reason,auth.uid());
 insert into academy_commission_ledger(booking_id,chapter,instructor_id,entry_type,gross,commission,instructor_share,commission_pct,policy_version) values(p_booking,b.chapter,c.instructor_id,'refund',-p_amount,-com,-(p_amount-com),b.commission_pct,b.policy_version);
 update academy_bookings set status=case when p_amount=paid-refunded then 'refunded' else 'partially_refunded' end,updated_at=now() where id=p_booking;
 perform private.ac_notify(b.user_id,'Refund processed','KSh '||p_amount||' refunded for '||b.ref,'skills-academy.html#learning');
 perform private.ac_audit('refund','booking',p_booking,b.chapter,jsonb_build_object('amount',p_amount,'commission_reversed',com,'reason',p_reason));
end$$;

create or replace function public.academy_mark_complete(p_booking uuid) returns text language plpgsql security definer set search_path=public as $$
declare b academy_bookings; c academy_courses; nm text; ins text; cr text;
begin
 select * into b from academy_bookings where id=p_booking; if not found then raise exception 'Booking not found'; end if;
 select * into c from academy_courses where id=b.course_id;
 if c.instructor_id<>auth.uid() and not private.ac_team(b.chapter) then raise exception 'Only the instructor can record completion'; end if;
 if b.status not in ('enrolled','partially_refunded') then raise exception 'Only enrolled learners can be marked complete'; end if;
 select full_name into nm from academy_profiles where user_id=b.user_id;
 select display_name into ins from academy_instructor_profiles where user_id=c.instructor_id;
 cr:='ASA-CERT-'||to_char(now(),'YYYY')||'-'||lpad(nextval('academy_cert_seq')::text,5,'0');
 perform set_config('academy.internal','1',true);
 update academy_bookings set status='completed',updated_at=now() where id=p_booking;
 update academy_progress set percent=100,completed_at=now(),updated_at=now() where booking_id=p_booking;
 insert into academy_certificates(ref,booking_id,user_id,learner_name,course_title,instructor_name) values(cr,p_booking,b.user_id,coalesce(nm,'Learner'),c.title,ins);
 perform private.ac_notify(b.user_id,'Certificate available','Your ASA TUK Skills Academy certificate of completion for '||c.title||' is ready.','skills-academy.html#learning');
 perform private.ac_audit('completed','booking',p_booking,b.chapter,jsonb_build_object('certificate',cr));
 return cr;
end$$;

create or replace function public.academy_record_attendance(p_booking uuid) returns void language plpgsql security definer set search_path=public as $$
declare c academy_courses; b academy_bookings;
begin
 select * into b from academy_bookings where id=p_booking; select * into c from academy_courses where id=b.course_id;
 if c.instructor_id<>auth.uid() and not private.ac_team(b.chapter) then raise exception 'Not permitted'; end if;
 perform set_config('academy.internal','1',true);
 update academy_progress set attended=attended+1,percent=least(99,percent+10),updated_at=now() where booking_id=p_booking;
end$$;

create or replace function public.academy_record_payout(p_instructor uuid, p_chapter text, p_amount numeric, p_reference text) returns void language plpgsql security definer set search_path=public as $$
declare earned numeric; paid numeric;
begin
 if not private.ac_fin(p_chapter) then raise exception 'Only authorised finance officials can record payouts'; end if;
 select coalesce(sum(l.instructor_share),0) into earned from academy_commission_ledger l join academy_bookings b on b.id=l.booking_id where l.instructor_id=p_instructor and l.chapter=p_chapter and (b.status in ('completed') or l.entry_type='refund');
 select coalesce(sum(amount),0) into paid from academy_payouts where instructor_id=p_instructor and chapter=p_chapter;
 if p_amount<=0 or p_amount>earned-paid then raise exception 'Amount exceeds eligible earnings (KSh %). Earnings become eligible after completion.',earned-paid; end if;
 insert into academy_payouts(instructor_id,chapter,amount,reference,status,approved_by) values(p_instructor,p_chapter,p_amount,p_reference,'paid',auth.uid());
 perform private.ac_notify(p_instructor,'Payout recorded','KSh '||p_amount||' paid. Ref '||coalesce(p_reference,'-'),'skills-academy.html#teach');
 perform private.ac_audit('payout','instructor',p_instructor,p_chapter,jsonb_build_object('amount',p_amount,'reference',p_reference));
end$$;

-- ---------- public / read helpers ----------
create or replace function public.academy_catalogue() returns jsonb language sql stable security definer set search_path=public as $$
 select coalesce(jsonb_agg(x order by x->>'next_session' nulls last),'[]'::jsonb) from (
  select jsonb_build_object('id',c.id,'title',c.title,'chapter',c.chapter,'category',k.name,'category_id',c.category_id,'level',c.level,'format',c.format,'duration_hours',c.duration_hours,'class_size',c.class_size,'fee',c.approved_fee,'commission_pct',c.commission_pct,'architects_only',c.architects_only,'description',c.description,'thumbnail_url',c.thumbnail_url,'instructor_id',c.instructor_id,'instructor',p.display_name,'verified',coalesce(p.verified,false),
   'next_session',(select min(s.starts_at) from academy_sessions s where s.course_id=c.id and s.starts_at>now()),
   'seats_left',(select coalesce(sum(s.capacity-(select count(*) from academy_bookings b where b.session_id=s.id and (b.status in ('payment_processing','paid','enrolled','completed') or (b.status='pending_payment' and b.expires_at>now()))) ),0) from academy_sessions s where s.course_id=c.id and s.starts_at>now()),
   'rating',(select round(avg(rating),1) from academy_reviews r where r.course_id=c.id and not r.hidden),'reviews',(select count(*) from academy_reviews r where r.course_id=c.id and not r.hidden)) x
  from academy_courses c left join academy_categories k on k.id=c.category_id left join academy_instructor_profiles p on p.user_id=c.instructor_id where c.status='active') t $$;

create or replace function public.academy_course_detail(p_id uuid) returns jsonb language plpgsql stable security definer set search_path=public as $$
declare c academy_courses; r jsonb;
begin
 select * into c from academy_courses where id=p_id and status='active'; if not found then return null; end if;
 select jsonb_build_object('id',c.id,'title',c.title,'chapter',c.chapter,'category',(select name from academy_categories where id=c.category_id),'description',c.description,'level',c.level,'format',c.format,'duration_hours',c.duration_hours,'class_size',c.class_size,'fee',c.approved_fee,'commission_pct',c.commission_pct,'requirements',c.requirements,'outcomes',c.outcomes,'outline',c.outline,'architects_only',c.architects_only,'thumbnail_url',c.thumbnail_url,
  'instructor',(select jsonb_build_object('id',p.user_id,'name',p.display_name,'bio',p.bio,'photo_url',p.photo_url,'verified',p.verified,'skills',p.skills,'portfolio_url',p.portfolio_url) from academy_instructor_profiles p where p.user_id=c.instructor_id),
  'sessions',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'starts_at',s.starts_at,'ends_at',s.ends_at,'venue',s.venue,'seats_left',s.capacity-(select count(*) from academy_bookings b where b.session_id=s.id and (b.status in ('payment_processing','paid','enrolled','completed') or (b.status='pending_payment' and b.expires_at>now())))) order by s.starts_at),'[]') from academy_sessions s where s.course_id=c.id and s.starts_at>now()),
  'reviews',(select coalesce(jsonb_agg(jsonb_build_object('rating',r.rating,'comment',r.comment,'at',r.created_at) order by r.created_at desc),'[]') from academy_reviews r where r.course_id=c.id and not r.hidden)) into r;
 return r;
end$$;

create or replace function public.academy_instructors() returns jsonb language sql stable security definer set search_path=public as $$
 select coalesce(jsonb_agg(jsonb_build_object('id',p.user_id,'name',p.display_name,'bio',p.bio,'photo_url',p.photo_url,'chapter',p.chapter,'skills',p.skills,'portfolio_url',p.portfolio_url,'courses',(select count(*) from academy_courses c where c.instructor_id=p.user_id and c.status='active')) order by p.display_name),'[]')
 from academy_instructor_profiles p where p.verified and p.status='active' $$;

create or replace function public.academy_verify_certificate(p_ref text) returns jsonb language sql stable security definer set search_path=public as $$
 select jsonb_build_object('valid',true,'learner',learner_name,'course',course_title,'instructor',instructor_name,'issued_at',issued_at,'issuer','ASA TUK Skills Academy certificate of completion (not a university qualification)') from academy_certificates where ref=upper(btrim(p_ref)) $$;

create or replace function public.academy_roster(p_course uuid) returns jsonb language plpgsql stable security definer set search_path=public as $$
declare c academy_courses;
begin
 select * into c from academy_courses where id=p_course; if not found then return '[]'; end if;
 if c.instructor_id<>auth.uid() and not private.ac_staff(c.chapter) then raise exception 'Not permitted'; end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('booking_id',b.id,'ref',b.ref,'name',p.full_name,'type',p.learner_type,'status',b.status,'percent',g.percent,'attended',g.attended,'session',b.session_id) order by b.created_at),'[]') from academy_bookings b left join academy_profiles p on p.user_id=b.user_id left join academy_progress g on g.booking_id=b.id where b.course_id=p_course and b.status<>'cancelled');
end$$;

create or replace function public.academy_my_access() returns jsonb language sql stable security definer set search_path=public as $$
 select jsonb_build_object('admin',private.ac_admin(),'oversight',private.ac_oversight(),
  'team',(select coalesce(jsonb_agg(ch),'[]') from (values('Architecture'),('Urban Planning')) v(ch) where private.ac_team(ch)),
  'sg',(select coalesce(jsonb_agg(ch),'[]') from (values('Architecture'),('Urban Planning')) v(ch) where private.ac_sg(ch)),
  'fin',(select coalesce(jsonb_agg(ch),'[]') from (values('Architecture'),('Urban Planning')) v(ch) where private.ac_fin(ch))) $$;

create or replace function public.academy_overview(p_chapter text default null) returns jsonb language plpgsql stable security definer set search_path=public as $$
declare chs text[]; r jsonb;
begin
 select array_agg(ch) into chs from (values('Architecture'),('Urban Planning')) v(ch) where private.ac_staff(ch) and (p_chapter is null or ch=p_chapter);
 if chs is null then raise exception 'Not permitted'; end if;
 select jsonb_build_object(
  'applications',(select count(*) from academy_instructor_applications where chapter=any(chs) and status<>'draft'),
  'pending_review',(select count(*) from academy_instructor_applications where chapter=any(chs) and status='pending_academic_review'),
  'pending_sg',(select count(*) from academy_instructor_applications where chapter=any(chs) and status='pending_sg'),
  'approved_instructors',(select count(*) from academy_instructor_profiles where chapter=any(chs) and verified),
  'rejected',(select count(*) from academy_instructor_applications where chapter=any(chs) and status='rejected'),
  'active_courses',(select count(*) from academy_courses where chapter=any(chs) and status='active'),
  'awaiting_acceptance',(select count(*) from academy_courses where chapter=any(chs) and status='awaiting_acceptance'),
  'bookings',(select count(*) from academy_bookings where chapter=any(chs) and status<>'cancelled'),
  'pending_payments',(select count(*) from academy_bookings where chapter=any(chs) and status='pending_payment' and expires_at>now()),
  'enrolled',(select count(*) from academy_bookings where chapter=any(chs) and status in ('enrolled','completed')),
  'gross',case when (select bool_or(private.ac_fin(c)) from unnest(chs) c) then (select coalesce(sum(gross),0) from academy_commission_ledger where chapter=any(chs)) end,
  'commission',case when (select bool_or(private.ac_fin(c)) from unnest(chs) c) then (select coalesce(sum(commission),0) from academy_commission_ledger where chapter=any(chs)) end,
  'instructor_share',case when (select bool_or(private.ac_fin(c)) from unnest(chs) c) then (select coalesce(sum(instructor_share),0) from academy_commission_ledger where chapter=any(chs)) end,
  'refunds',(select count(*) from academy_support_requests where kind in ('refund','dispute') and status='open' and private.ac_oversight()),
  'learners',(select count(distinct user_id) from academy_bookings where chapter=any(chs))) into r;
 return r;
end$$;

create or replace function public.academy_applicant_view(p_id uuid) returns jsonb language plpgsql stable security definer set search_path=public as $$
declare a academy_instructor_applications;
begin
 select * into a from academy_instructor_applications where id=p_id; if not found then return null; end if;
 if a.user_id<>auth.uid() and not (private.ac_team(a.chapter) or private.ac_sg(a.chapter)) then raise exception 'Not permitted'; end if;
 return jsonb_build_object('app',to_jsonb(a),'reviews',(select coalesce(jsonb_agg(to_jsonb(r) order by r.created_at),'[]') from academy_academic_reviews r where application_id=p_id and (a.user_id<>auth.uid())),'decisions',(select coalesce(jsonb_agg(to_jsonb(d) order by d.created_at),'[]') from academy_approval_decisions d where application_id=p_id and (a.user_id<>auth.uid())),'documents',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'name',x.name,'kind',x.kind,'path',x.path)),'[]') from academy_instructor_documents x where application_id=p_id));
end$$;

-- grants
do $$ declare f text; begin
 foreach f in array array['academy_submit_application(uuid)','academy_review(uuid,text,numeric,text)','academy_decide(uuid,text,numeric,text,text)','academy_accept_terms(uuid)','academy_set_course_status(uuid,text,text)','academy_set_policy(numeric,boolean,boolean,text)','academy_book(uuid,uuid)','academy_cancel_booking(uuid)','academy_verify_payment(uuid,text,text,numeric)','academy_refund(uuid,numeric,text)','academy_mark_complete(uuid)','academy_record_attendance(uuid)','academy_record_payout(uuid,text,numeric,text)','academy_roster(uuid)','academy_my_access()','academy_overview(text)','academy_applicant_view(uuid)'] loop
  execute format('revoke all on function public.%s from public, anon; grant execute on function public.%s to authenticated',f,f);
 end loop;
 foreach f in array array['academy_catalogue()','academy_course_detail(uuid)','academy_instructors()','academy_verify_certificate(text)'] loop
  execute format('revoke all on function public.%s from public; grant execute on function public.%s to anon, authenticated',f,f);
 end loop;
end$$;
grant select on academy_categories, academy_policy_versions, academy_reviews to anon;

-- storage
insert into storage.buckets(id,name,public,file_size_limit) values('academy-private','academy-private',false,10485760),('academy-public','academy-public',true,5242880) on conflict (id) do nothing;
create policy ac_priv_ins on storage.objects for insert to authenticated with check (bucket_id='academy-private' and (storage.foldername(name))[1]=auth.uid()::text);
create policy ac_priv_sel on storage.objects for select to authenticated using (bucket_id='academy-private' and ((storage.foldername(name))[1]=auth.uid()::text or exists(select 1 from academy_instructor_documents d join academy_instructor_applications a on a.id=d.application_id where d.path=name and (private.ac_team(a.chapter) or private.ac_sg(a.chapter)))));
create policy ac_priv_del on storage.objects for delete to authenticated using (bucket_id='academy-private' and (storage.foldername(name))[1]=auth.uid()::text);
create policy ac_pub_ins on storage.objects for insert to authenticated with check (bucket_id='academy-public' and (storage.foldername(name))[1]=auth.uid()::text);
create policy ac_pub_sel on storage.objects for select using (bucket_id='academy-public');

create or replace function public.academy_my_bookings() returns jsonb language sql stable security definer set search_path=public as $$
 select coalesce(jsonb_agg(jsonb_build_object('id',b.id,'ref',b.ref,'status',b.status,'amount',b.amount,'created_at',b.created_at,'expires_at',b.expires_at,'course_id',c.id,'title',c.title,'chapter',c.chapter,'format',c.format,'instructor',p.display_name,'session_start',s.starts_at,'venue',s.venue,'join_link',case when b.status in ('enrolled','completed','partially_refunded') then s.join_link end,'percent',g.percent,'completed_at',g.completed_at,'cert_ref',ce.ref,'reviewed',exists(select 1 from academy_reviews r where r.booking_id=b.id)) order by b.created_at desc),'[]'::jsonb)
 from academy_bookings b join academy_courses c on c.id=b.course_id left join academy_instructor_profiles p on p.user_id=c.instructor_id left join academy_sessions s on s.id=b.session_id left join academy_progress g on g.booking_id=b.id left join academy_certificates ce on ce.booking_id=b.id where b.user_id=auth.uid() $$;
revoke all on function public.academy_my_bookings() from public, anon;
grant execute on function public.academy_my_bookings() to authenticated;
