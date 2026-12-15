-- 1.1 Employee hierarchy
--
-- Employees(EmployeeID, Name, ManagerID)
--
-- Returns every employee paired with each ancestor manager up to (and
-- including) the CEO, with levels_up telling you how far above the employee
-- that manager sits. The direct manager is 1 level up -- there's no
-- meaningful "level 0" row for a manager pairing, since that would mean
-- pairing the employee with themselves.
--
-- The CEO (or any employee with no manager) is added as its own row,
-- separately from the recursive climb, with manager_id = NULL and
-- levels_up = 0 -- "top of the chain, no manager above". That's a different
-- kind of fact than an employee-to-ancestor pair, so it doesn't belong
-- inside the recursive CTE itself; UNION ALL after it keeps the two
-- concerns separate and also handles multiple roots for free.

WITH RECURSIVE emp_hierarchy AS (
    SELECT
        e.EmployeeID AS emp_id,
        e.Name       AS emp_name,
        e.ManagerID  AS manager_id,
        1            AS levels_up
    FROM Employees e
    WHERE e.ManagerID IS NOT NULL

    UNION ALL

    SELECT
        h.emp_id,
        h.emp_name,
        m.ManagerID  AS manager_id,
        h.levels_up + 1
    FROM emp_hierarchy h
    JOIN Employees m
      ON m.EmployeeID = h.manager_id
    WHERE m.ManagerID IS NOT NULL   -- stop once we've reached the CEO
)
SELECT emp_id, emp_name, manager_id, levels_up
FROM emp_hierarchy

UNION ALL

-- Anyone with no manager (the CEO, or any other root) -- level 0, no manager above
SELECT
    e.EmployeeID,
    e.Name,
    NULL,
    0
FROM Employees e
WHERE e.ManagerID IS NULL

ORDER BY emp_id, levels_up;
