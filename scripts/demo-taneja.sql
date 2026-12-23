-- Demo data for Taneja Public School, to show every part of Godview.
--
-- Creates the school (slug "taneja") if it isn't there, with the same owners
-- as Tejas, then fills it with made-up people and records dated around the
-- day it's run: students, staff, fees, attendance, results, timetable,
-- homework, syllabus, notices, calendar, admissions, buses, parent messages
-- and requests, certificates, staff check-ins, visitors, achievements and
-- homework hand-ins. Based on demo-tejas.sql.
--
-- Parent login (parent app): mobile 6000000003, password vivaan2016
--   (two children: Vivaan Anand, Grade 5 A and Inaya Anand, KG 2 A)
--
-- Running it again wipes the demo records and builds them fresh. It refuses
-- to run if the school has any student it didn't make (admission no. TAN-...).
--
-- The address is made up and check-in uses a stand-in location (Mavericks's).
-- No UPI ID is set, so nobody can send real money to it.

do $demo$
declare
  parent_phone constant text := '+916000000003';
  dom constant text := '@taneja.demo.godview.in';

  sid uuid; ses uuid;
  t date := (now() at time zone 'Asia/Kolkata')::date;  -- today, school time
  h_tuition uuid; h_annual uuid; h_transport uuid; plan_monthly uuid;
  bus1 uuid; bus2 uuid; r1 uuid; r2 uuid;
  stops uuid[] := '{}';

  classes text[] := array['Nursery', 'KG 1', 'KG 2', '1', '2', '3', '4', '5', '6', '7', '8', '9', '10'];
  two_sections text[] := array['1', '2', '3', '4', '5'];
  girls text[] := array['Aadhya', 'Ananya', 'Diya', 'Ishita', 'Kavya', 'Meera', 'Myra', 'Navya', 'Pari', 'Riya',
                        'Saanvi', 'Sara', 'Tanvi', 'Vanya', 'Zoya', 'Kiara', 'Avni', 'Nisha', 'Simran', 'Inaya'];
  boys text[] := array['Vivaan', 'Arjun', 'Ayaan', 'Dev', 'Ishaan', 'Kabir', 'Krish', 'Laksh', 'Neel', 'Om',
                       'Reyansh', 'Rohan', 'Sahil', 'Shaurya', 'Vihaan', 'Yash', 'Aditya', 'Kunal', 'Manav', 'Rudra'];
  surnames text[] := array['Agarwal', 'Bansal', 'Chauhan', 'Gupta', 'Jain', 'Kapoor', 'Khurana', 'Malhotra', 'Mehta', 'Arora',
                           'Kamboj', 'Rana', 'Rawat', 'Saini', 'Sethi', 'Singh', 'Tyagi', 'Verma', 'Goyal', 'Joshi'];
  dads text[] := array['Rajesh', 'Sanjay', 'Amit', 'Vikas', 'Manoj', 'Sunil', 'Deepak', 'Rakesh', 'Anil', 'Pankaj'];
  moms text[] := array['Sunita', 'Neha', 'Priya', 'Anjali', 'Kavita', 'Rekha', 'Pooja', 'Seema', 'Ritu', 'Shalini'];

  -- Teachers: email name, name, title, subject they teach
  tch text[] := array[
    'shalini.kapoor', 'Shalini Kapoor', 'Nursery Teacher', 'Drawing',
    'geeta.rani', 'Geeta Rani', 'PRT', 'Maths',
    'nidhi.bansal', 'Nidhi Bansal', 'PRT', 'EVS',
    'komal.rawat', 'Komal Rawat', 'PRT', 'Hindi',
    'pallavi.jain', 'Pallavi Jain', 'PRT English', 'English',
    'ashok.tyagi', 'Ashok Tyagi', 'TGT Maths', 'Maths',
    'nitin.chauhan', 'Nitin Chauhan', 'TGT Science', 'Science',
    'rashmi.joshi', 'Rashmi Joshi', 'TGT English', 'English',
    'mukesh.yadav', 'Mukesh Yadav', 'TGT Social Science', 'Social Science',
    'suresh.rana', 'Suresh Rana', 'TGT Hindi', 'Hindi',
    'jasleen.kaur', 'Jasleen Kaur', 'Computer Teacher', 'Computer',
    'vikram.saini', 'Vikram Saini', 'PTI', 'Games'];
  nt int := 12;
  principal constant text := 'principal' || dom;
  accounts constant text := 'accounts' || dom;

  c text; sec text; sections text[];
  n int := 0; i int; k int; ci int := 0; p int;
  stu uuid; pay uuid;
  girl boolean; first text; surname text; birth date; age int;
  monthly numeric; paid_through int;
  d date; st text; t_email text;
  subj text; subjects text[]; mk numeric;
  m date; amt numeric; on_bus boolean; stop uuid;
  vivaan uuid; inaya uuid; kids uuid[] := '{}';
  months int := (extract(year from age(date_trunc('month', t), date '2026-04-01')) * 12
                 + extract(month from age(date_trunc('month', t), date '2026-04-01')))::int + 1; -- months so far, Apr = 1
begin
  perform setseed(0.61);

  select id into sid from public.schools where slug = 'taneja';
  if sid is null then
    insert into public.schools (slug, name, short_name, board, principal_name, address, city, state, pincode, phone, email, office_hours, theme_color)
    values ('taneja', 'Taneja Public School', 'Taneja', 'CBSE', 'Dr. Sunita Narang', '12 Demo Road', 'Ambala', 'Haryana', '133001',
            '+91 6000000400', 'demo@godview.in', 'Mon to Sat, 8:00 am to 2:00 pm', 'ocean')
    returning id into sid;
    insert into public.school_members (school_id, email, role, full_name, added_by)
    select sid, m.email, 'owner', m.full_name, 'demo script'
    from public.school_members m join public.schools o on o.id = m.school_id
    where o.slug = 'tejas' and m.role = 'owner';
    if not found then raise exception 'Tejas has no owner to copy.'; end if;
    insert into public.academic_sessions (school_id, name, starts_on, ends_on) values (sid, '2026-27', '2026-04-01', '2027-03-31');
  end if;
  select id into ses from public.academic_sessions where school_id = sid and name = '2026-27';
  if ses is null then raise exception 'Taneja has no 2026-27 session.'; end if;
  if exists (select 1 from public.students where school_id = sid and admission_no not like 'TAN-%') then
    raise exception 'Taneja has students this script didn''t make. Not touching it.';
  end if;
  if exists (select 1 from public.guardians where phone = parent_phone and school_id <> sid) then
    raise exception 'Parent number % is used in another school. Change parent_phone.', parent_phone;
  end if;

  -- ----- Clear earlier demo records -----
  delete from public.fee_allocations where school_id = sid;
  delete from public.fee_payments where school_id = sid;
  delete from public.fee_invoices where school_id = sid;
  delete from public.fee_schedule where school_id = sid;
  delete from public.fee_heads where school_id = sid;
  delete from public.student_certificates where school_id = sid;
  -- Receipt and certificate numbers start again (staff and student numbers carry on)
  delete from public.school_counters where school_id = sid and (name = 'receipt' or name like 'cert\_%');
  delete from public.messages where school_id = sid;
  delete from public.parent_requests where school_id = sid;
  delete from public.attendance where school_id = sid;
  delete from public.exam_results where school_id = sid;
  delete from public.homework where school_id = sid;
  delete from public.syllabus where school_id = sid;
  delete from public.datesheets where school_id = sid;
  delete from public.timetable_slots where school_id = sid;
  delete from public.notices where school_id = sid;
  delete from public.calendar_events where school_id = sid;
  delete from public.admissions where school_id = sid;
  delete from public.staff_checkins where school_id = sid;
  delete from public.visitors where school_id = sid;
  delete from public.student_achievements where school_id = sid;
  delete from public.guardian_students where school_id = sid;
  delete from public.guardians where school_id = sid;
  delete from public.student_private where school_id = sid;
  delete from public.student_enrolments where school_id = sid;
  delete from public.students where school_id = sid;
  delete from public.teacher_classes where school_id = sid;
  delete from public.bus_stops where school_id = sid;
  delete from public.bus_routes where school_id = sid;
  delete from public.buses where school_id = sid;
  delete from public.school_members where school_id = sid and email like '%' || dom;
  delete from public.employees where school_id = sid and email like '%' || dom;

  -- ----- Check-in on, at a stand-in location -----
  update public.schools s set checkin_enabled = true, checkin_radius_m = 150, checkin_late_after = '08:15',
    lat = coalesce(s.lat, m.lat), lng = coalesce(s.lng, m.lng)
  from public.schools m where s.id = sid and m.slug = 'mavericks';

  -- ----- Classes: Nursery to Grade 10, Grades 1 to 5 in two sections -----
  delete from public.school_grades where school_id = sid;
  for i in 1 .. array_length(classes, 1) loop
    insert into public.school_grades (school_id, code, label, sort, sections, seats)
    values (sid, classes[i], case when classes[i] ~ '^\d+$' then 'Grade ' || classes[i] else classes[i] end, i - 1,
            case when classes[i] = any (two_sections) then array['A', 'B'] else array['A'] end, 40);
  end loop;

  -- ----- Staff -----
  insert into public.school_members (school_id, email, role, full_name, designation, phone, added_by) values
    (sid, principal, 'principal', 'Dr. Sunita Narang', 'Principal', '+91 6000000400', 'demo script'),
    (sid, accounts, 'accountant', 'Naresh Gupta', 'Accountant', '+91 6000000401', 'demo script');
  for i in 1 .. nt loop
    insert into public.school_members (school_id, email, role, full_name, designation, phone, added_by)
    values (sid, tch[i * 4 - 3] || dom, 'teacher', tch[i * 4 - 2], tch[i * 4 - 1],
            '+91 60000004' || lpad((i + 10)::text, 2, '0'), 'demo script');
  end loop;
  update public.employees e set subjects = tch[i4.i * 4], qualification = case when tch[i4.i * 4 - 1] like 'TGT%' then 'M.A., B.Ed.' else 'B.A., B.Ed.' end,
    joining_date = make_date(2018 + (i4.i % 7), 1 + (i4.i % 12), 1)
  from generate_series(1, nt) i4(i)
  where e.school_id = sid and e.email = tch[i4.i * 4 - 3] || dom;

  -- ----- Buses, routes and stops -----
  insert into public.buses (school_id, number, name, seats, model, status, driver_name, driver_phone, conductor_name, conductor_phone,
                            insurance_until, fitness_until, puc_until, permit_until, has_gps, has_cctv, has_speed_governor, has_first_aid)
  values (sid, 'HR 01 TP 1024', 'Bus 1', 40, 'Tata Starbus', 'active', 'Jaswant Singh', '6000000501', 'Raju', '6000000502',
          t + 210, t + 120, t + 25, t + 300, true, true, true, true)
  returning id into bus1;
  insert into public.buses (school_id, number, name, seats, model, status, driver_name, driver_phone, conductor_name, conductor_phone,
                            insurance_until, fitness_until, puc_until, permit_until, has_gps, has_cctv, has_speed_governor, has_first_aid)
  values (sid, 'HR 01 TP 2048', 'Bus 2', 32, 'Force Traveller', 'active', 'Karnail Singh', '6000000503', 'Sonu', '6000000504',
          t + 90, t + 12, t + 160, t + 250, true, false, true, true)
  returning id into bus2;
  insert into public.bus_routes (school_id, name, sort, bus_id, morning_at, evening_at) values (sid, 'Route 1: City', 0, bus1, '07:05', '14:10') returning id into r1;
  insert into public.bus_routes (school_id, name, sort, bus_id, morning_at, evening_at) values (sid, 'Route 2: Villages', 1, bus2, '06:50', '14:10') returning id into r2;
  with s(route, name, ord, pick, dropt) as (values
    (r1, 'Bus Stand', 0, '07:05', '14:45'), (r1, 'Model Town', 1, '07:15', '14:35'), (r1, 'Civil Lines', 2, '07:22', '14:28'),
    (r1, 'Railway Road', 3, '07:30', '14:20'),
    (r2, 'Village Chowk', 0, '06:50', '15:00'), (r2, 'Canal Bridge', 1, '07:02', '14:48'), (r2, 'Main Market', 2, '07:15', '14:35'))
  insert into public.bus_stops (school_id, route_id, name, sort, pickup_at, drop_at)
  select sid, route, name, ord, pick::time, dropt::time from s order by route, ord;
  select array_agg(id order by route_id, sort) into stops from public.bus_stops where school_id = sid;

  -- ----- Fee structure -----
  insert into public.fee_heads (school_id, name, sort) values (sid, 'Tuition Fee', 0) returning id into h_tuition;
  insert into public.fee_heads (school_id, name, sort) values (sid, 'Annual Charges', 1) returning id into h_annual;
  insert into public.fee_heads (school_id, name, sort) values (sid, 'Transport Fee', 2) returning id into h_transport;
  select id into plan_monthly from public.fee_plans where school_id = sid and name = 'Monthly';
  foreach c in array classes loop
    insert into public.fee_schedule (school_id, session_id, class, head_id, amount, frequency, start_month, due_day, plan_id)
    values (sid, ses, c, h_tuition,
            case when c in ('Nursery', 'KG 1', 'KG 2') then 1800 when c in ('1', '2', '3', '4', '5') then 2200
                 when c in ('6', '7', '8') then 2600 else 3000 end, 'monthly', 4, 10, plan_monthly);
  end loop;
  insert into public.fee_schedule (school_id, session_id, class, head_id, amount, frequency, start_month, due_day)
  values (sid, ses, null, h_annual, 6000, 'annual', 4, 10);
  for i in 1 .. array_length(stops, 1) loop
    insert into public.fee_schedule (school_id, session_id, class, head_id, amount, frequency, start_month, due_day, plan_id, stop_id)
    values (sid, ses, null, h_transport, case when i <= 4 then 700 else 900 end, 'monthly', 4, 10, plan_monthly, stops[i]);
  end loop;

  -- ----- Class teachers and subject teachers -----
  foreach c in array classes loop
    sections := case when c = any (two_sections) then array['A', 'B'] else array['A'] end;
    foreach sec in array sections loop
      ci := ci + 1;
      t_email := case when c in ('Nursery', 'KG 1', 'KG 2') then tch[1] when c in ('1', '2') then tch[(1 + (ci % 4)) * 4 + 1]
                      else tch[(1 + (ci % (nt - 1))) * 4 + 1] end || dom;
      insert into public.teacher_classes (school_id, email, session_id, class, section, is_class_teacher)
      values (sid, t_email, ses, c, sec, true) on conflict do nothing;
    end loop;
  end loop;

  -- ----- Students -----
  foreach c in array classes loop
    sections := case when c = any (two_sections) then array['A', 'B'] else array['A'] end;
    age := case c when 'Nursery' then 3 when 'KG 1' then 4 when 'KG 2' then 5 else 5 + c::int end;
    monthly := case when c in ('Nursery', 'KG 1', 'KG 2') then 1800 when c in ('1', '2', '3', '4', '5') then 2200
                    when c in ('6', '7', '8') then 2600 else 3000 end;
    subjects := case when c in ('Nursery', 'KG 1', 'KG 2') then array['English', 'Hindi', 'Maths', 'Drawing']
                     when c::text in ('1', '2', '3', '4', '5') then array['English', 'Hindi', 'Maths', 'EVS', 'Computer']
                     else array['English', 'Hindi', 'Maths', 'Science', 'Social Science', 'Computer'] end;

    foreach sec in array sections loop
      select email into t_email from public.teacher_classes where school_id = sid and session_id = ses and class = c and section = sec and is_class_teacher;
      for k in 1 .. 7 loop
        n := n + 1;
        girl := random() < 0.5;
        first := case when girl then girls[1 + floor(random() * 20)::int] else boys[1 + floor(random() * 20)::int] end;
        surname := surnames[1 + floor(random() * 20)::int];
        birth := make_date(2026 - age - 1, 1 + floor(random() * 12)::int, 1 + floor(random() * 28)::int);
        if c = '5' and sec = 'A' and k = 1 then girl := false; first := 'Vivaan'; surname := 'Anand'; birth := '2016-08-14'; end if;
        if c = 'KG 2' and k = 1 then girl := true; first := 'Inaya'; surname := 'Anand'; birth := '2021-02-03'; end if;
        -- Two birthdays today
        if (c = '3' and sec = 'B' and k = 2) or (c = '8' and k = 4) then
          birth := make_date(2026 - age - 1, extract(month from t)::int, least(extract(day from t)::int, 28));
          if extract(day from t) > 28 then birth := make_date(2026 - age - 1, extract(month from t)::int, extract(day from t)::int); end if;
        end if;

        insert into public.students (school_id, admission_no, name, gender, dob, father_name, mother_name, admission_date, status)
        values (sid, 'TAN-' || lpad(n::text, 4, '0'), first || ' ' || surname, case when girl then 'F' else 'M' end, birth,
                case when surname = 'Anand' then 'Rohit Anand' else dads[1 + floor(random() * 10)::int] || ' ' || surname end,
                case when surname = 'Anand' then 'Shweta Anand' else moms[1 + floor(random() * 10)::int] || ' ' || surname end,
                make_date(2026 - floor(random() * 5)::int, 4, 1 + floor(random() * 10)::int),
                case when k = 7 and n % 5 = 0 then 'inactive' else 'active' end)
        returning id into stu;
        if surname = 'Anand' then kids := kids || stu; end if;
        if first = 'Vivaan' and surname = 'Anand' then vivaan := stu; end if;
        if first = 'Inaya' and surname = 'Anand' then inaya := stu; end if;

        insert into public.student_enrolments (student_id, session_id, school_id, class, section, roll_no, status, fee_plan_id)
        values (stu, ses, sid, c, sec, k::text, case when k = 7 and n % 5 = 0 then 'inactive' else 'active' end, plan_monthly);

        -- A third of the students come by bus (the trigger adds transport dues from this month)
        on_bus := surname = 'Anand' or random() < 0.34;
        stop := case when on_bus then stops[1 + floor(random() * array_length(stops, 1))::int] end;
        insert into public.student_private (student_id, school_id, father_phone, mother_phone, address, city, state, category, religion,
                                            uses_bus, bus_stop_id, pickup_point)
        values (stu, sid,
                case when surname = 'Anand' then parent_phone else '+9160000' || lpad((60000 + n)::text, 5, '0') end,
                case when random() < 0.5 then '+9160000' || lpad((70000 + n)::text, 5, '0') end,
                (10 + floor(random() * 200)::int) || ', ' || (array['Model Town', 'Civil Lines', 'Railway Road', 'Village Chowk', 'Sector 17'])[1 + floor(random() * 5)::int],
                null, 'Haryana',
                (array['General', 'OBC', 'SC', 'General'])[1 + floor(random() * 4)::int],
                (array['Hindu', 'Sikh', 'Hindu', 'Muslim'])[1 + floor(random() * 4)::int],
                on_bus, stop, (select name from public.bus_stops where id = stop));

        -- Dues: annual in April, tuition April to March
        insert into public.fee_invoices (school_id, session_id, student_id, head_id, period, label, amount, due_date)
        values (sid, ses, stu, h_annual, 'annual', 'Annual', 6000, '2026-04-10') on conflict do nothing;
        for i in 0 .. 11 loop
          m := ('2026-04-01'::date + make_interval(months => i))::date;
          insert into public.fee_invoices (school_id, session_id, student_id, head_id, period, label, amount, due_date)
          values (sid, ses, stu, h_tuition, to_char(m, 'YYYY-MM'), to_char(m, 'Mon YYYY'), monthly, m + 9) on conflict do nothing;
        end loop;

        -- Payments: most are paid up to this month, some are behind; a few paid today
        paid_through := case when first = 'Vivaan' and surname = 'Anand' then months - 2
                             when random() < 0.68 then months
                             when random() < 0.6 then months - 1
                             when random() < 0.6 then months - 3
                             else months - 5 end;
        for i in 0 .. paid_through - 1 loop
          m := ('2026-04-01'::date + make_interval(months => i))::date;
          select coalesce(sum(fi.amount), 0) into amt from public.fee_invoices fi
          where fi.student_id = stu and fi.session_id = ses and date_trunc('month', fi.due_date) = m;
          continue when amt = 0;
          d := case when i = months - 1 and n % 9 = 0 then t                       -- collected today
                    when i = months - 1 then least(t, m + 3 + floor(random() * 12)::int)
                    else m + floor(random() * 9)::int end;
          insert into public.fee_payments (school_id, student_id, amount, method, paid_on, receipt_no, status, received_by, collected_by, created_at)
          values (sid, stu, amt, (array['cash', 'upi', 'upi', 'cheque', 'cash'])[1 + floor(random() * 5)::int], d,
                  public.next_receipt_no(sid), 'success', accounts, 'Naresh Gupta',
                  (d + time '10:00' + make_interval(mins => floor(random() * 300)::int)) at time zone 'Asia/Kolkata')
          returning id into pay;
          insert into public.fee_allocations (payment_id, invoice_id, school_id, amount)
          select pay, fi.id, sid, fi.amount from public.fee_invoices fi
          where fi.student_id = stu and fi.session_id = ses and date_trunc('month', fi.due_date) = m;
        end loop;

        -- Attendance from 1 October (Mon to Sat, not in the Diwali break);
        -- today, Grades 7 and 9 haven't marked yet
        d := '2026-10-01';
        while d <= t loop
          if extract(isodow from d) < 7 and d not between '2026-11-07' and '2026-11-10'
             and not (d = t and c in ('7', '9')) then
            st := case when random() < 0.9 then 'present' when random() < 0.45 then 'absent'
                       when random() < 0.5 then 'late' else 'leave' end;
            insert into public.attendance (student_id, day, school_id, session_id, status, marked_by)
            values (stu, d, sid, ses, st, t_email);
          end if;
          d := d + 1;
        end loop;

        -- Results: Unit Test 1 (out of 20) and Half Yearly (out of 100), Grade 1 and up
        if c ~ '^\d+$' then
          foreach subj in array subjects loop
            mk := 9 + floor(random() * 12);
            insert into public.exam_results (school_id, session_id, student_id, exam, subject, marks, max_marks, entered_by)
            values (sid, ses, stu, 'Unit Test 1', subj, mk, 20, t_email);
            mk := 42 + floor(random() * 57);
            insert into public.exam_results (school_id, session_id, student_id, exam, subject, marks, max_marks, grade, entered_by)
            values (sid, ses, stu, 'Half Yearly', subj, mk, 100,
                    case when mk >= 91 then 'A1' when mk >= 81 then 'A2' when mk >= 71 then 'B1' when mk >= 61 then 'B2'
                         when mk >= 51 then 'C1' else 'C2' end, t_email);
          end loop;
        end if;
      end loop;

      -- Timetable: six periods, Monday to Saturday; Games once a week
      for p in 1 .. 6 loop
        for i in 1 .. 6 loop
          subj := case when (i + p) % 7 = 0 then 'Games' else subjects[1 + ((i * 2 + p) % array_length(subjects, 1))] end;
          insert into public.timetable_slots (school_id, session_id, class, section, day_of_week, period_no, subject, teacher_email)
          values (sid, ses, c, sec, i, p, subj,
                  (select tch[j * 4 - 3] || dom from generate_series(1, nt) j
                   where tch[j * 4] = subj and (subj not in ('Maths', 'English') or (j in (2, 5)) = (case when c ~ '^\d+$' then c::int else 0 end <= 5))
                   limit 1));
        end loop;
      end loop;

      -- Homework: today and yesterday
      insert into public.homework (school_id, session_id, class, section, subject, body, due_date, created_by, author_name, created_at)
      values
        (sid, ses, c, sec, subjects[1], 'Learn the new words from today''s lesson and write each in a sentence.', t + 1, t_email,
         (select full_name from public.school_members where school_id = sid and email = t_email), (t + time '13:20') at time zone 'Asia/Kolkata'),
        (sid, ses, c, sec, subjects[3], case when c !~ '^\d+$' then 'Practise writing numbers 1 to 50.' else 'Do exercise 6.2, questions 1 to 8, in your notebook.' end,
         t + 2, t_email, (select full_name from public.school_members where school_id = sid and email = t_email),
         (t - 1 + time '13:05') at time zone 'Asia/Kolkata');
    end loop;
  end loop;

  -- Teachers teach their subject in the classes on the timetable
  insert into public.teacher_classes (school_id, email, session_id, class, section, is_class_teacher)
  select distinct sid, ts.teacher_email, ses, ts.class, ts.section, false
  from public.timetable_slots ts
  where ts.school_id = sid and ts.teacher_email is not null
    and not exists (select 1 from public.teacher_classes x where x.school_id = sid and x.session_id = ses
                    and x.email = ts.teacher_email and x.class = ts.class and x.section is not distinct from ts.section);

  -- ----- Syllabus (Grade 1 and up) -----
  insert into public.syllabus (school_id, session_id, class, section, subject, unit, chapter, body, created_by, author_name)
  select sid, ses, g.code, null, x.subject, x.unit, x.chapter, x.body, principal, 'Dr. Sunita Narang'
  from public.school_grades g
  cross join (values
    ('English', 'Term 1', 'Reading and comprehension', 'Two unseen passages, new words, and answering in full sentences.'),
    ('English', 'Term 2', 'Grammar', 'Nouns, pronouns, verbs and tenses, with a short letter or story.'),
    ('Maths', 'Term 1', 'Numbers and operations', 'Place value, the four operations and word problems.'),
    ('Maths', 'Term 2', 'Fractions and geometry', 'Fractions, decimals, shapes, perimeter and area.'),
    ('Hindi', 'Term 1', 'पाठ 1 से 6', 'पाठ, शब्दार्थ, प्रश्न-उत्तर और व्याकरण।'),
    ('Science', 'Term 2', 'Living world', 'Plants, animals, food and the human body.')
  ) x(subject, unit, chapter, body)
  where g.school_id = sid and g.code ~ '^\d+$' and (x.subject <> 'Science' or case when g.code ~ '^\d+$' then g.code::int else 0 end >= 6);

  -- ----- Datesheet: Unit Test 3 in January -----
  insert into public.datesheets (school_id, session_id, class, section, exam_name, subject, exam_date, start_time, notes, created_by, author_name)
  select sid, ses, g.code, null, 'Unit Test 3', s.subject, date '2027-01-11' + s.ord * 2, '9:00 am',
         case when s.subject = 'Maths' then 'Bring a geometry box' end, principal, 'Dr. Sunita Narang'
  from public.school_grades g
  cross join (values (0, 'English'), (1, 'Maths'), (2, 'Hindi'), (3, 'EVS / Science')) s(ord, subject)
  where g.school_id = sid and g.code ~ '^\d+$';

  -- ----- Notices -----
  insert into public.notices (school_id, title, body, for_parents, pinned, created_by, author_name, category, event_on, created_at) values
    (sid, 'Annual Day on 6 February',
     'Our Annual Day is on Saturday, 6 February, at 10 am in the school auditorium. Parents are warmly invited.',
     true, true, principal, 'Dr. Sunita Narang', 'cultural', '2027-02-06', now() - interval '2 days'),
    (sid, 'Winter break from 25 December',
     'School stays closed from 25 December to 1 January. Classes start again on Saturday, 2 January.',
     true, false, principal, 'Dr. Sunita Narang', 'other', null, now() - interval '1 day'),
    (sid, 'Unit Test 3 datesheet',
     'Unit Test 3 for Grades 1 to 10 begins on 11 January. The datesheet is in the app under Planner.',
     true, false, principal, 'Dr. Sunita Narang', 'academic', '2027-01-11', now() - interval '5 hours'),
    (sid, 'Inter-house football final',
     'Congratulations to Agni House, winners of the inter-house football final.',
     true, false, principal, 'Dr. Sunita Narang', 'sports', null, now() - interval '6 days'),
    (sid, 'Staff meeting on Monday',
     'All teachers please stay back for 30 minutes after school on Monday to plan the Annual Day.',
     false, false, principal, 'Dr. Sunita Narang', 'other', null, now() - interval '3 hours');

  -- ----- Calendar -----
  insert into public.calendar_events (school_id, title, kind, starts_on, ends_on, note, for_parents, created_by) values
    (sid, 'Diwali break', 'holiday', '2026-11-07', '2026-11-10', '', true, principal),
    (sid, 'Half Yearly exams', 'exam', '2026-09-21', '2026-09-30', '', true, principal),
    (sid, 'Annual Day', 'event', '2027-02-06', null, '10 am, school auditorium', true, principal),
    (sid, 'Winter break', 'holiday', '2026-12-25', '2027-01-01', '', true, principal),
    (sid, 'Parent-teacher meeting', 'meeting', '2027-01-09', null, '9 am to 12 noon', true, principal),
    (sid, 'Unit Test 3', 'exam', '2027-01-11', '2027-01-17', '', true, principal),
    (sid, 'Republic Day', 'holiday', '2027-01-26', null, 'Flag hoisting at 8:30 am', true, principal),
    (sid, 'Final exams begin', 'exam', '2027-02-22', null, '', true, principal),
    (sid, 'Staff training', 'other', t + 3, null, 'In the library after school', false, principal);

  -- ----- Admissions for 2027-28 -----
  insert into public.admissions (school_id, stage, name, class_wanted, session_name, parent_name, parent_phone, source, follow_up, note,
                                 gender, dob, registration_no, registered_on, fee, fee_method, fee_paid_on, test_on, test_result,
                                 lost_reason, lost_from, admitted_on, created_by, created_at) values
    (sid, 'enquiry', 'Advik Sharma', 'Nursery', '2027-28', 'Mohit Sharma', '+916000080001', 'Walk-in', t + 2, 'Wants the school bus from Model Town', 'M', '2023-06-11', null, null, null, null, null, null, null, null, null, null, accounts, now() - interval '1 day'),
    (sid, 'enquiry', 'Kiara Bansal', 'KG 1', '2027-28', 'Neha Bansal', '+916000080002', 'Website', t, 'Call back after 5 pm', 'F', '2022-09-02', null, null, null, null, null, null, null, null, null, null, accounts, now() - interval '3 days'),
    (sid, 'enquiry', 'Rudra Saini', '6', '2027-28', 'Vikas Saini', '+916000080003', 'Referral', t + 5, null, 'M', '2016-01-20', null, null, null, null, null, null, null, null, null, null, accounts, now() - interval '6 hours'),
    (sid, 'enquiry', 'Myra Kapoor', '1', '2027-28', 'Ankit Kapoor', '+916000080004', 'Hoarding', t - 1, 'Asked about fees', 'F', '2021-03-15', null, null, null, null, null, null, null, null, null, null, accounts, now() - interval '9 days'),
    (sid, 'registered', 'Vihaan Goyal', 'Nursery', '2027-28', 'Sunil Goyal', '+916000080005', 'Walk-in', null, null, 'M', '2023-04-28', 'REG-2027-001', t - 12, 500, 'upi', t - 12, t + 6, null, null, null, null, accounts, now() - interval '14 days'),
    (sid, 'registered', 'Pari Arora', '3', '2027-28', 'Deepak Arora', '+916000080006', 'Referral', null, 'Transfer certificate pending', 'F', '2019-07-09', 'REG-2027-002', t - 8, 500, 'cash', t - 8, t - 2, 'passed', null, null, null, accounts, now() - interval '10 days'),
    (sid, 'admitted', 'Kabir Sethi', 'KG 1', '2027-28', 'Amit Sethi', '+916000080007', 'Website', null, null, 'M', '2022-11-30', 'REG-2027-003', t - 20, 500, 'upi', t - 20, t - 15, 'passed', null, null, t - 10, accounts, now() - interval '22 days'),
    (sid, 'lost', 'Tanvi Mehta', '2', '2027-28', 'Rakesh Mehta', '+916000080008', 'Walk-in', null, null, 'F', '2020-05-05', null, null, null, null, null, null, null, 'Chose a school nearer home', 'enquiry', null, accounts, now() - interval '18 days');

  -- ----- Parents: the demo parent's children are linked by the shared number -----
  update public.guardians set name = 'Rohit Anand' where school_id = sid and phone = parent_phone;

  -- ----- Messages and requests from parents -----
  insert into public.messages (school_id, student_id, from_parent, author, author_name, author_role, body, created_at)
  select sid, x.stu, x.fp, x.author, x.nm, x.rl, x.body, now() - x.ago
  from (values
    (vivaan, true, parent_phone, 'Rohit Anand', 'father', 'Good morning ma''am, Vivaan has a dentist appointment at 12. I''ll pick him up at 11:30.', interval '26 hours'),
    (vivaan, false, 'pallavi.jain' || dom, 'Pallavi Jain', 'teacher', 'Noted, thank you. He can collect his homework from me before leaving.', interval '25 hours'),
    (vivaan, true, parent_phone, 'Rohit Anand', 'father', 'Is the Annual Day practice on Saturday too?', interval '40 minutes'),
    (inaya, true, parent_phone, 'Shweta Anand', 'mother', 'Inaya''s water bottle was left in the bus yesterday. Could you please check?', interval '3 hours')
  ) x(stu, fp, author, nm, rl, body, ago);
  insert into public.messages (school_id, student_id, from_parent, author, author_name, author_role, body, created_at)
  select sid, s.id, true, sp.father_phone, s.father_name, 'father', b.body, now() - b.ago
  from (select row_number() over (order by s.admission_no) rn, s.* from public.students s where s.school_id = sid and s.status = 'active' and s.father_name not like '% Anand') s
  join public.student_private sp on sp.student_id = s.id
  join (values (12, 'Sir, can we pay the December fee online this time?', interval '2 hours'),
               (33, 'My son will be absent tomorrow for a family function.', interval '5 hours')) b(rn, body, ago) on b.rn = s.rn;

  insert into public.parent_requests (school_id, student_id, guardian_id, kind, subject, body, leave_from, leave_to, certificate_type, status, response, handled_by, handled_at, created_by, created_at)
  select sid, x.stu, (select g.id from public.guardians g where g.school_id = sid and g.phone = parent_phone), x.kind, x.subject, x.body, x.lf, x.lt, x.cert, x.status, x.resp, x.hb, x.ha, parent_phone, now() - x.ago
  from (values
    (vivaan, 'leave', 'Leave for a family wedding', 'Vivaan will be away for my brother''s wedding.', t + 4, t + 5, null, 'open', null, null, null::timestamptz, interval '5 hours'),
    (inaya, 'certificate', 'Bonafide certificate', 'Needed for her passport application.', null, null, 'bonafide', 'open', null, null, null, interval '1 day'),
    (vivaan, 'leave', 'Fever', 'Vivaan has a fever and will rest at home.', t - 9, t - 8, null, 'approved', 'Get well soon, Vivaan.', principal, now() - interval '9 days', interval '10 days')
  ) x(stu, kind, subject, body, lf, lt, cert, status, resp, hb, ha, ago);

  -- ----- Certificates issued -----
  insert into public.student_certificates (school_id, student_id, kind, serial_no, details, issued_on, issued_by)
  select sid, s.id, x.kind, x.serial, jsonb_build_object(
           'name', s.name, 'father', s.father_name, 'mother', s.mother_name, 'gender', s.gender, 'dob', s.dob,
           'admission_no', s.admission_no, 'admission_date', s.admission_date, 'srn', '', 'category', '',
           'class_label', case when e.class ~ '^\d+$' then 'Grade ' || e.class else e.class end, 'section', e.section,
           'session', '2026-27', 'purpose', x.purpose, 'conduct', 'Good', 'from', '', 'to', '', 'left', false),
         t - x.ago, principal
  from (values (1, 'bonafide', 'BF-000001', 'Bank account', 20), (2, 'bonafide', 'BF-000002', 'Passport', 6),
               (3, 'dob', 'DOB-000001', 'Sports trials', 3), (4, 'character', 'CC-000001', '', 1)) x(rn, kind, serial, purpose, ago)
  join (select row_number() over (order by s.admission_no desc) rn, s.* from public.students s where s.school_id = sid and s.status = 'active') s on s.rn = x.rn * 7
  join public.student_enrolments e on e.student_id = s.id and e.session_id = ses;
  insert into public.school_counters (school_id, name, value) values (sid, 'cert_bonafide', 2), (sid, 'cert_dob', 1), (sid, 'cert_character', 1)
  on conflict (school_id, name) do update set value = excluded.value;

  -- ----- Staff check-ins: the last three weeks and today -----
  insert into public.staff_checkins (school_id, email, day, in_at, in_distance_m, in_accuracy_m, out_at, out_distance_m, out_accuracy_m)
  select sid, m.email, dd::date,
         (dd::date + time '07:50' + make_interval(mins => floor(random() * (case when random() < 0.15 then 45 else 24 end))::int)) at time zone 'Asia/Kolkata',
         floor(10 + random() * 60)::int, floor(5 + random() * 20)::int,
         case when dd::date < t then (dd::date + time '14:20' + make_interval(mins => floor(random() * 40)::int)) at time zone 'Asia/Kolkata' end,
         case when dd::date < t then floor(10 + random() * 60)::int end, case when dd::date < t then floor(5 + random() * 20)::int end
  from public.school_members m
  cross join generate_series(t - 21, t, interval '1 day') dd
  where m.school_id = sid and m.email like '%' || dom
    and extract(isodow from dd) < 7
    and not (dd::date = t and m.email in ('suresh.rana' || dom, 'jasleen.kaur' || dom, 'accounts' || dom))  -- not in yet today
    and random() < case when dd::date = t then 1 else 0.94 end;

  -- ----- Visitors, achievements and homework hand-ins -----
  insert into public.visitors (school_id, name, phone, purpose, meeting, in_at, out_at, created_by)
  select sid, x.name, x.phone, x.purpose, x.meeting, now() - x.ago, case when x.stay is not null then now() - x.ago + x.stay end, principal
  from (values
    ('Mohit Sharma', '6000080001', 'Admission', 'Front desk', interval '70 minutes', interval '30 minutes'),
    ('Neeraj Books', '6000080011', 'Delivery', 'Naresh Gupta', interval '50 minutes', interval '15 minutes'),
    ('Rohit Anand', '6000000003', 'Meeting', 'Pallavi Jain', interval '20 minutes', null),
    ('Sunil Goyal', '6000080005', 'Admission', 'Dr. Sunita Narang', interval '26 hours', interval '40 minutes')
  ) x(name, phone, purpose, meeting, ago, stay);

  insert into public.student_achievements (school_id, student_id, title, category, won_on, created_by)
  select sid, s.id, x.title, x.cat, t - x.ago, principal
  from (values (5, 'Won the district chess championship', 'sports', 2), (21, 'First in the inter-school science quiz', 'academic', 5),
               (38, 'Best solo dance, Ambala Youth Festival', 'cultural', 9), (52, 'Led the tree plantation drive', 'environment', 14),
               (70, 'Gold in the 100 m sprint', 'sports', 18)) x(rn, title, cat, ago)
  join (select row_number() over (order by admission_no) rn, id from public.students where school_id = sid and status = 'active') s on s.rn = x.rn;
  insert into public.student_achievements (school_id, student_id, title, category, won_on, created_by)
  values (sid, vivaan, 'Second in the Hindi poem recitation', 'cultural', t - 4, principal);

  insert into public.homework_handins (homework_id, student_id, school_id, late, marked_by)
  select h.id, e.student_id, sid, random() < 0.1, h.created_by
  from public.homework h join public.student_enrolments e
    on e.school_id = sid and e.session_id = ses and e.class = h.class and e.section = h.section and e.status = 'active'
  where h.school_id = sid and h.created_at < t::timestamp at time zone 'Asia/Kolkata' and random() < 0.8;

  -- None of the made-up parent numbers may belong to a parent in a real school
  if exists (select 1 from public.guardians g join public.guardians o on o.phone = g.phone and o.school_id <> g.school_id where g.school_id = sid) then
    raise exception 'A made-up parent number clashes with another school. Nothing was saved.';
  end if;

  raise notice 'Taneja demo ready: % students', n;
end
$demo$;

-- What it made
select
  (select count(*) from public.students s join public.schools x on x.id = s.school_id where x.slug = 'taneja') students,
  (select count(*) from public.school_members s join public.schools x on x.id = s.school_id where x.slug = 'taneja') staff,
  (select count(*) from public.fee_payments s join public.schools x on x.id = s.school_id where x.slug = 'taneja') payments,
  (select coalesce(sum(amount), 0) from public.fee_payments s join public.schools x on x.id = s.school_id where x.slug = 'taneja' and s.paid_on = (now() at time zone 'Asia/Kolkata')::date) collected_today,
  (select count(*) from public.fee_invoices s join public.schools x on x.id = s.school_id where x.slug = 'taneja' and s.head_id in (select id from public.fee_heads where name = 'Transport Fee')) transport_dues,
  (select count(*) from public.attendance s join public.schools x on x.id = s.school_id where x.slug = 'taneja') attendance,
  (select count(*) from public.timetable_slots s join public.schools x on x.id = s.school_id where x.slug = 'taneja') timetable,
  (select count(*) from public.guardians s join public.schools x on x.id = s.school_id where x.slug = 'taneja') parents,
  (select count(*) from public.guardian_students gs join public.guardians g on g.id = gs.guardian_id join public.schools x on x.id = g.school_id where x.slug = 'taneja' and g.phone = '+916000000003') demo_parent_kids,
  (select count(*) from public.staff_checkins s join public.schools x on x.id = s.school_id where x.slug = 'taneja' and s.day = (now() at time zone 'Asia/Kolkata')::date) checked_in_today,
  (select count(*) from public.employees s join public.schools x on x.id = s.school_id where x.slug = 'taneja') employees;
