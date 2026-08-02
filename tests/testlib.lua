local Test = {
    failed = 0,
    passed = 0,
}

local function formatValue(value)
    if type(value) == "string" then
        return string.format("%q", value)
    end

    return tostring(value)
end

function Test.equal(actual, expected, message)
    if actual ~= expected then
        error(
            (message or "values differ")
                .. ": expected "
                .. formatValue(expected)
                .. ", got "
                .. formatValue(actual),
            2
        )
    end
end

function Test.truthy(value, message)
    if not value then
        error(message or "expected a truthy value", 2)
    end
end

function Test.falsy(value, message)
    if value then
        error(message or "expected a falsy value", 2)
    end
end

function Test.contains(values, expected, message)
    for _, value in ipairs(values) do
        if value == expected then
            return
        end
    end

    error((message or "value not found") .. ": " .. formatValue(expected), 2)
end

function Test.run(name, callback)
    local ok, err = pcall(callback)
    if ok then
        Test.passed = Test.passed + 1
        io.write("ok - ", name, "\n")
    else
        Test.failed = Test.failed + 1
        io.stderr:write("not ok - ", name, "\n", tostring(err), "\n")
    end
end

function Test.finish()
    io.write(
        string.format(
            "%d passed, %d failed\n",
            Test.passed,
            Test.failed
        )
    )

    if Test.failed > 0 then
        os.exit(1)
    end
end

return Test
